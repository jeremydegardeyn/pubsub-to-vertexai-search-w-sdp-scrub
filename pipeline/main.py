"""
Entry point for the Pub/Sub → SDP Scrub → Vertex AI Embeddings → BigQuery pipeline.

Pipeline stages
───────────────
1. ReadFromPubSub         — consume messages from a Pub/Sub subscription
2. ParsePubSubMessageFn   — deserialise JSON, validate, assign uuid
3. DLPScrubFn             — de-identify US PII via Sensitive Data Protection
4. BatchElements          — adaptive batching for efficient Vertex AI API calls
5. GenerateEmbeddingsFn   — call Vertex AI text-embedding-004 in batches
6. WriteToBigQuery        — STORAGE_WRITE_API (exactly-once, low cost)
   UpsertToVectorSearchFn — optional fan-out to Vertex AI Vector Search

Dead-letter records from stages 2 and 3 are captured in a separate BQ table.

Usage
─────
# Local test
python -m pipeline.main \\
  --runner DirectRunner \\
  --pubsub-subscription projects/strongsville-city-schools/subscriptions/text-ingest-sub \\
  --dlp-inspect-template projects/strongsville-city-schools/locations/us-east1/inspectTemplates/us-pii-inspect \\
  --dlp-deidentify-template projects/strongsville-city-schools/locations/us-east1/deidentifyTemplates/us-pii-deidentify

# Dataflow (defaults match the strongsville-city-schools project)
python -m pipeline.main \\
  --pubsub-subscription projects/strongsville-city-schools/subscriptions/text-ingest-sub \\
  --dlp-inspect-template projects/strongsville-city-schools/locations/us-east1/inspectTemplates/us-pii-inspect \\
  --dlp-deidentify-template projects/strongsville-city-schools/locations/us-east1/deidentifyTemplates/us-pii-deidentify \\
  --service-account dataflow-embeddings-sa@strongsville-city-schools.iam.gserviceaccount.com
"""

import logging
import sys

import apache_beam as beam
from apache_beam.io import ReadFromPubSub
from apache_beam.transforms.util import BatchElements

from pipeline.options import build_pipeline_options, parse_args
from pipeline.schemas import MAX_BATCH_SIZE, EMBEDDINGS_TABLE_SCHEMA
from pipeline.transforms.dlp_scrub import DLPScrubFn
from pipeline.transforms.embed import GenerateEmbeddingsFn
from pipeline.transforms.parse import ParsePubSubMessageFn
from pipeline.transforms.sinks import UpsertToVectorSearchFn, write_to_bigquery

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s — %(message)s",
)
logger = logging.getLogger(__name__)


def run(args, beam_args):
    opts = build_pipeline_options(args, beam_args)

    bq_table        = f"{args.project}:{args.bq_dataset}.{args.bq_table}"
    dead_letter_tbl = f"{args.project}:{args.bq_dataset}.{args.bq_table}_dead_letter"

    # Collect dead-letter outputs from multiple stages into a single list;
    # they all share the same schema and are written to one dead-letter table.
    dead_letter_outputs = []

    with beam.Pipeline(options=opts) as pipeline:

        # ── 1. Ingest ──────────────────────────────────────────────────────────
        raw_messages = pipeline | "ReadPubSub" >> ReadFromPubSub(
            subscription    = args.pubsub_subscription,
            with_attributes = True,   # gives us PubsubMessage objects (id, data, attrs)
        )

        # ── 2. Parse ───────────────────────────────────────────────────────────
        parse_results = raw_messages | "ParseMessages" >> beam.ParDo(
            ParsePubSubMessageFn()
        ).with_outputs(ParsePubSubMessageFn.DEAD_LETTER, main="parsed")

        parsed        = parse_results["parsed"]
        dead_letter_outputs.append(parse_results[ParsePubSubMessageFn.DEAD_LETTER])

        # ── 3. DLP PII scrub ───────────────────────────────────────────────────
        dlp_results = parsed | "DLPScrub" >> beam.ParDo(
            DLPScrubFn(
                project                  = args.project,
                location                 = args.vertex_location,
                deidentify_template_name = args.dlp_deidentify_template,
                inspect_template_name    = args.dlp_inspect_template,
            )
        ).with_outputs(DLPScrubFn.DEAD_LETTER, main="scrubbed")

        scrubbed      = dlp_results["scrubbed"]
        dead_letter_outputs.append(dlp_results[DLPScrubFn.DEAD_LETTER])

        # ── 4. Batch for efficient Vertex AI API calls ─────────────────────────
        # BatchElements auto-tunes batch size based on observed throughput;
        # capped at MAX_BATCH_SIZE (250) to respect the Vertex AI API limit.
        batched = scrubbed | "BatchElements" >> BatchElements(
            min_batch_size = 1,
            max_batch_size = MAX_BATCH_SIZE,
        )

        # ── 5. Generate embeddings ─────────────────────────────────────────────
        embedded = batched | "GenerateEmbeddings" >> beam.ParDo(
            GenerateEmbeddingsFn(
                project    = args.project,
                location   = args.vertex_location,
                model_name = args.embedding_model,
            )
        )

        # ── 6a. Write to BigQuery (primary sink) ───────────────────────────────
        # Flatten all dead-letter streams into one PCollection before writing.
        all_dead_letters = (
            dead_letter_outputs
            | "FlattenDeadLetters" >> beam.Flatten()
        )

        write_to_bigquery(
            pcoll             = (embedded, all_dead_letters),
            bq_table          = bq_table,
            dead_letter_table = dead_letter_tbl,
        )

        # ── 6b. Vertex AI Vector Search (optional secondary sink) ──────────────
        if args.vector_search_endpoint and args.vector_search_deployed_index:
            _ = embedded | "UpsertVectorSearch" >> beam.ParDo(
                UpsertToVectorSearchFn(
                    project               = args.project,
                    location              = args.vertex_location,
                    index_endpoint_name   = args.vector_search_endpoint,
                    deployed_index_id     = args.vector_search_deployed_index,
                )
            )
        else:
            logger.info(
                "Vector Search sink disabled "
                "(pass --vector-search-endpoint and --vector-search-deployed-index to enable)"
            )

    logger.info("Pipeline submitted.")


def main(argv=None):
    args, beam_args = parse_args(argv)
    run(args, beam_args)


if __name__ == "__main__":
    main(sys.argv[1:])
