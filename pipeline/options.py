"""
CLI argument parsing and Dataflow PipelineOptions assembly.

All GCP resource defaults are pre-filled for the strongsville-city-schools project.
Pass --runner DirectRunner for local testing.
"""

import argparse

from apache_beam.options.pipeline_options import (
    PipelineOptions,
    SetupOptions,
    WorkerOptions,
)

# ── Defaults ──────────────────────────────────────────────────────────────────
DEFAULT_PROJECT          = "strongsville-city-schools"
DEFAULT_REGION           = "us-east1"          # GCP equivalent of AWS us-east-1
DEFAULT_TEMP_LOCATION    = "gs://scs-dataflow/tmp"
DEFAULT_STAGING_LOCATION = "gs://scs-dataflow/staging"
DEFAULT_BQ_DATASET       = "embeddings"
DEFAULT_BQ_TABLE         = "text_embeddings"
DEFAULT_EMBEDDING_MODEL  = "text-embedding-004"
DEFAULT_MACHINE_TYPE     = "n1-standard-4"
DEFAULT_NUM_WORKERS      = 2
DEFAULT_MAX_WORKERS      = 20


def parse_args(argv=None):
    parser = argparse.ArgumentParser(
        description=(
            "Streaming pipeline: Pub/Sub → SDP PII Scrub → "
            "Vertex AI Embeddings → BigQuery / Vector Search"
        )
    )

    # ── GCP core ──────────────────────────────────────────────────────────────
    parser.add_argument("--project",         default=DEFAULT_PROJECT)
    parser.add_argument("--region",          default=DEFAULT_REGION)
    parser.add_argument("--vertex-location", default=DEFAULT_REGION,
                        help="Vertex AI region (defaults to --region)")

    # ── Pub/Sub ───────────────────────────────────────────────────────────────
    parser.add_argument(
        "--pubsub-subscription", required=True,
        help="Full subscription resource name: projects/PROJECT/subscriptions/NAME",
    )

    # ── Sensitive Data Protection (DLP) ───────────────────────────────────────
    parser.add_argument(
        "--dlp-inspect-template", required=True,
        help=(
            "Full DLP inspect template name: "
            "projects/PROJECT/locations/REGION/inspectTemplates/ID"
        ),
    )
    parser.add_argument(
        "--dlp-deidentify-template", required=True,
        help=(
            "Full DLP deidentify template name: "
            "projects/PROJECT/locations/REGION/deidentifyTemplates/ID"
        ),
    )

    # ── BigQuery ──────────────────────────────────────────────────────────────
    parser.add_argument("--bq-dataset",  default=DEFAULT_BQ_DATASET)
    parser.add_argument("--bq-table",    default=DEFAULT_BQ_TABLE)

    # ── Vertex AI Vector Search (optional secondary sink) ─────────────────────
    parser.add_argument(
        "--vector-search-endpoint", default=None,
        help=(
            "Full resource name of the deployed index endpoint: "
            "projects/PROJECT/locations/REGION/indexEndpoints/ID"
        ),
    )
    parser.add_argument(
        "--vector-search-deployed-index", default=None,
        help="Deployed index ID within the endpoint",
    )

    # ── Embedding model ───────────────────────────────────────────────────────
    parser.add_argument("--embedding-model", default=DEFAULT_EMBEDDING_MODEL)

    # ── Dataflow runner ───────────────────────────────────────────────────────
    parser.add_argument(
        "--runner", default="DataflowRunner",
        choices=["DataflowRunner", "DirectRunner"],
    )
    parser.add_argument("--temp-location",    default=DEFAULT_TEMP_LOCATION)
    parser.add_argument("--staging-location", default=DEFAULT_STAGING_LOCATION)
    parser.add_argument("--num-workers",   type=int, default=DEFAULT_NUM_WORKERS)
    parser.add_argument("--max-workers",   type=int, default=DEFAULT_MAX_WORKERS)
    parser.add_argument("--machine-type",  default=DEFAULT_MACHINE_TYPE)
    parser.add_argument(
        "--service-account", default=None,
        help="Dataflow worker service account email (leave blank to use project default)",
    )

    return parser.parse_known_args(argv)


def build_pipeline_options(args, beam_args):
    """Construct a PipelineOptions object from parsed CLI args."""
    opts = PipelineOptions(
        beam_args,
        runner            = args.runner,
        project           = args.project,
        region            = args.region,
        temp_location     = args.temp_location,
        staging_location  = args.staging_location,
        streaming         = True,
        save_main_session = True,   # ships global-scope imports to Dataflow workers
    )

    opts.view_as(SetupOptions).requirements_file = "requirements.txt"

    worker = opts.view_as(WorkerOptions)
    worker.num_workers         = args.num_workers
    worker.max_num_workers     = args.max_workers
    worker.machine_type        = args.machine_type
    worker.disk_size_gb        = 50

    if args.service_account:
        worker.service_account_email = args.service_account

    return opts
