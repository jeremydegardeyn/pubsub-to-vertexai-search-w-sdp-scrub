"""
Step 3 — Generate text embeddings via Vertex AI text-embedding-004.

This DoFn receives *batched* records (a List[Dict]) produced by the upstream
BatchElements transform and issues a single Vertex AI API call per chunk,
respecting the 250-item-per-request hard limit.

The Vertex AI SDK is initialised lazily in setup() — never serialised.
Exponential back-off is applied for quota / service errors.

Records that fail after all retries are logged and dropped; add a dead-letter
TaggedOutput here if you need guaranteed delivery.
"""

import logging
import time
from datetime import datetime, timezone
from typing import Dict, Iterator, List

import apache_beam as beam
from google.api_core.exceptions import ResourceExhausted, ServiceUnavailable

from pipeline.schemas import MAX_BATCH_SIZE, MAX_RETRIES, RETRY_BASE_DELAY

logger = logging.getLogger(__name__)


class GenerateEmbeddingsFn(beam.DoFn):
    """
    Calls the Vertex AI text-embedding API for a batch of records.

    Upstream BatchElements handles adaptive batch sizing; this DoFn further
    splits batches that exceed the API's MAX_BATCH_SIZE (250).

    Args:
        project:     GCP project ID.
        location:    Vertex AI region (e.g. 'us-east1').
        model_name:  Embedding model to use (default: 'text-embedding-004').
    """

    def __init__(self, project: str, location: str, model_name: str):
        self._project    = project
        self._location   = location
        self._model_name = model_name
        self._model      = None  # initialised in setup()

    # ── Lifecycle ──────────────────────────────────────────────────────────────

    def setup(self):
        """Initialise Vertex AI SDK once per Dataflow worker process."""
        import vertexai
        from vertexai.language_models import TextEmbeddingModel

        vertexai.init(project=self._project, location=self._location)
        self._model = TextEmbeddingModel.from_pretrained(self._model_name)
        logger.info("[worker] Vertex AI embedding model loaded: %s", self._model_name)

    # ── Main processing ────────────────────────────────────────────────────────

    def process(self, batch: List[Dict]) -> Iterator[Dict]:
        """
        `batch` is a List[Dict] produced by the upstream BatchElements transform.
        Split into ≤MAX_BATCH_SIZE chunks and call the Vertex AI API for each.
        """
        if not batch:
            return

        for start in range(0, len(batch), MAX_BATCH_SIZE):
            chunk = batch[start : start + MAX_BATCH_SIZE]
            try:
                yield from self._embed_chunk(chunk)
            except Exception as exc:
                logger.error(
                    "Dropping chunk of %d records after all retries: %s",
                    len(chunk), exc,
                )

    # ── Internal helpers ───────────────────────────────────────────────────────

    def _embed_chunk(self, chunk: List[Dict]) -> List[Dict]:
        """Call the Vertex AI API for one chunk with exponential back-off retry."""
        from vertexai.language_models import TextEmbeddingInput

        inputs = [
            TextEmbeddingInput(text=r["text"], task_type="RETRIEVAL_DOCUMENT")
            for r in chunk
        ]

        last_exc = None
        for attempt in range(MAX_RETRIES):
            try:
                results = self._model.get_embeddings(inputs)
                ts = datetime.now(timezone.utc).isoformat()
                return [
                    {
                        **record,
                        "embedding":       result.values,
                        "embedding_model": self._model_name,
                        "created_at":      ts,
                    }
                    for record, result in zip(chunk, results)
                ]
            except (ResourceExhausted, ServiceUnavailable) as exc:
                last_exc = exc
                delay = RETRY_BASE_DELAY * (2 ** attempt)
                logger.warning(
                    "Vertex AI quota/service error (attempt %d/%d), backing off %.1fs: %s",
                    attempt + 1, MAX_RETRIES, delay, exc,
                )
                time.sleep(delay)
            except Exception as exc:
                logger.error("Unrecoverable embedding error: %s", exc)
                raise

        raise RuntimeError(
            f"Vertex AI embedding failed after {MAX_RETRIES} attempts"
        ) from last_exc
