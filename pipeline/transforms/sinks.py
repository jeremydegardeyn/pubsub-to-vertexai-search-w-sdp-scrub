"""
Step 4 — Write embedded records to downstream sinks.

Two sinks are supported; they operate as a fan-out (both can run simultaneously):

  A. BigQuery (primary, always-on)
     Uses the Storage Write API for exactly-once semantics and lower cost.
     After the first rows land, run the SQL in terraform/modules/bigquery/
     vector_index.sql to create the VECTOR_SEARCH index.

  B. Vertex AI Vector Search (optional, high-scale ANN)
     Streams upserts to a deployed index endpoint using the streaming API.
     Requires the index to be created with index_update_method = STREAM_UPDATE.
     Pass --vector-search-endpoint and --vector-search-deployed-index to enable.
"""

import logging
from typing import Dict, Iterator

import apache_beam as beam
from apache_beam.io.gcp.bigquery import BigQueryDisposition, WriteToBigQuery

from pipeline.schemas import (
    DEAD_LETTER_TABLE_SCHEMA,
    EMBEDDINGS_TABLE_SCHEMA,
)

logger = logging.getLogger(__name__)


# ── A. BigQuery formatting ─────────────────────────────────────────────────────

def to_bq_row(record: Dict) -> Dict:
    """Reshape an embedded record into the BigQuery table schema."""
    return {
        "id":              record["id"],
        "source_text":     record["text"],
        "embedding":       record["embedding"],         # list[float] → REPEATED FLOAT64
        "metadata":        record.get("metadata"),
        "embedding_model": record["embedding_model"],
        "pii_scrubbed":    record.get("pii_scrubbed", False),
        "pii_types_found": record.get("pii_types_found"),
        "created_at":      record["created_at"],
        "pubsub_msg_id":   record.get("pubsub_msg_id"),
    }


def write_to_bigquery(pcoll, bq_table: str, dead_letter_table: str):
    """
    Write embedded records and dead-letter records to their respective BQ tables.

    Args:
        pcoll:              A tuple (embedded_pcoll, dead_letters_pcoll).
        bq_table:           Full BigQuery table spec: PROJECT:DATASET.TABLE
        dead_letter_table:  Full BigQuery table spec for dead-letter rows.
    """
    embedded, dead_letters = pcoll

    _ = (
        embedded
        | "FormatForBQ"    >> beam.Map(to_bq_row)
        | "WriteToBQ"      >> WriteToBigQuery(
            table              = bq_table,
            schema             = EMBEDDINGS_TABLE_SCHEMA,
            write_disposition  = BigQueryDisposition.WRITE_APPEND,
            create_disposition = BigQueryDisposition.CREATE_IF_NEEDED,
            # STORAGE_WRITE_API: exactly-once, lower cost than legacy streaming inserts
            method             = WriteToBigQuery.Method.STORAGE_WRITE_API,
        )
    )

    _ = (
        dead_letters
        | "WriteDeadLetters" >> WriteToBigQuery(
            table              = dead_letter_table,
            schema             = DEAD_LETTER_TABLE_SCHEMA,
            write_disposition  = BigQueryDisposition.WRITE_APPEND,
            create_disposition = BigQueryDisposition.CREATE_IF_NEEDED,
            method             = WriteToBigQuery.Method.STORAGE_WRITE_API,
        )
    )


# ── B. Vertex AI Vector Search ────────────────────────────────────────────────

class UpsertToVectorSearchFn(beam.DoFn):
    """
    Streams embedding upserts to a Vertex AI Vector Search index endpoint.

    Prerequisites (provisioned by Terraform):
      1. Vector Search index created with index_update_method = "STREAM_UPDATE"
      2. Index deployed to an index endpoint
      3. Dataflow SA granted roles/aiplatform.user

    The Vertex AI client is initialised lazily in setup() — never serialised.
    """

    def __init__(
        self,
        project: str,
        location: str,
        index_endpoint_name: str,
        deployed_index_id: str,
    ):
        self._project             = project
        self._location            = location
        self._index_endpoint_name = index_endpoint_name
        self._deployed_index_id   = deployed_index_id
        self._endpoint            = None  # initialised in setup()

    def setup(self):
        from google.cloud import aiplatform
        aiplatform.init(project=self._project, location=self._location)
        self._endpoint = aiplatform.MatchingEngineIndexEndpoint(
            index_endpoint_name=self._index_endpoint_name
        )
        logger.info(
            "[worker] Connected to Vector Search endpoint: %s", self._index_endpoint_name
        )

    def process(self, record: Dict) -> Iterator[Dict]:
        try:
            self._endpoint.upsert_datapoints(
                datapoints=[
                    {
                        "datapoint_id":  record["id"],
                        "feature_vector": record["embedding"],
                        # Add `restricts` here to enable filtered nearest-neighbour search,
                        # e.g.: "restricts": [{"namespace": "lang", "allow_list": ["en"]}]
                    }
                ],
                deployed_index_id=self._deployed_index_id,
            )
            yield record   # pass-through so BQ sink can still consume the same element
        except Exception as exc:
            logger.error(
                "Vector Search upsert failed for id=%s: %s", record.get("id"), exc
            )
