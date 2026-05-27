"""
Step 2 — Scrub US PII using Cloud Sensitive Data Protection (DLP API v2).

Each record's `text` field is de-identified via a Terraform-managed deidentify
template that replaces detected PII spans with their info-type name, e.g.:
    "Call John at 555-867-5309"  →  "Call [PERSON_NAME] at [PHONE_NUMBER]"

The DLP client is initialised lazily in setup() so it is never serialised
across the wire — safe for Dataflow workers.

Audit metadata added to each record:
    pii_scrubbed    : bool  — always True after successful scrub
    pii_types_found : str   — JSON array of detected info-type names (may be [])
"""

import json
import logging
import time
from typing import Dict, Iterator

import apache_beam as beam
from google.api_core.exceptions import GoogleAPICallError, ResourceExhausted

from pipeline.schemas import MAX_RETRIES, RETRY_BASE_DELAY

logger = logging.getLogger(__name__)


class DLPScrubFn(beam.DoFn):
    """
    De-identifies PII in record['text'] using Cloud Sensitive Data Protection.

    Args:
        project:                   GCP project ID.
        location:                  DLP API location (e.g. 'us-east1').
        deidentify_template_name:  Full resource name of the deidentify template.
        inspect_template_name:     Full resource name of the inspect template.
    """

    DEAD_LETTER = "dead_letter"

    def __init__(
        self,
        project: str,
        location: str,
        deidentify_template_name: str,
        inspect_template_name: str,
    ):
        self._project                   = project
        self._location                  = location
        self._deidentify_template_name  = deidentify_template_name
        self._inspect_template_name     = inspect_template_name
        self._client                    = None  # initialised in setup()

    # ── Lifecycle ──────────────────────────────────────────────────────────────

    def setup(self):
        """Called once per Dataflow worker process — initialise the DLP client."""
        from google.cloud import dlp_v2  # import here to avoid serialisation issues
        self._client = dlp_v2.DlpServiceClient()
        logger.info("[worker] DLP client initialised for project=%s location=%s",
                    self._project, self._location)

    # ── Main processing ────────────────────────────────────────────────────────

    def process(self, record: Dict) -> Iterator[Dict]:
        from google.cloud import dlp_v2

        parent = f"projects/{self._project}/locations/{self._location}"
        item   = dlp_v2.ContentItem(value=record["text"])

        request = dlp_v2.DeidentifyContentRequest(
            parent                   = parent,
            deidentify_template_name = self._deidentify_template_name,
            inspect_template_name    = self._inspect_template_name,
            item                     = item,
        )

        response = None
        last_exc = None

        for attempt in range(MAX_RETRIES):
            try:
                response = self._client.deidentify_content(request=request)
                break
            except ResourceExhausted as exc:
                last_exc = exc
                delay = RETRY_BASE_DELAY * (2 ** attempt)
                logger.warning(
                    "DLP quota exceeded (attempt %d/%d), backing off %.1fs",
                    attempt + 1, MAX_RETRIES, delay,
                )
                time.sleep(delay)
            except GoogleAPICallError as exc:
                # Non-retryable DLP error — send to dead-letter
                logger.error("DLP API error for id=%s: %s", record.get("id"), exc)
                yield beam.pvalue.TaggedOutput(
                    self.DEAD_LETTER,
                    {
                        "stage":     "dlp",
                        "raw":       record.get("text", ""),
                        "error":     str(exc),
                        "logged_at": _utc_now(),
                    },
                )
                return

        if response is None:
            logger.error(
                "DLP failed after %d attempts for id=%s — routing to dead-letter",
                MAX_RETRIES, record.get("id"),
            )
            yield beam.pvalue.TaggedOutput(
                self.DEAD_LETTER,
                {
                    "stage":     "dlp",
                    "raw":       record.get("text", ""),
                    "error":     f"Quota exhausted after {MAX_RETRIES} retries: {last_exc}",
                    "logged_at": _utc_now(),
                },
            )
            return

        # ── Extract detected info types from the transformation overview ───────
        pii_types = _extract_pii_types(response.overview)

        yield {
            **record,
            "text":            response.item.value,         # de-identified text
            "pii_scrubbed":    True,
            "pii_types_found": json.dumps(pii_types),       # e.g. ["EMAIL_ADDRESS"]
        }


# ── Helpers ────────────────────────────────────────────────────────────────────

def _extract_pii_types(overview) -> list:
    """
    Pull the list of info-type names that were actually detected and transformed.
    Returns an empty list when no PII was found (text was clean).
    """
    types_found = []
    try:
        for summary in overview.transformation_summaries:
            name = getattr(getattr(summary, "info_type", None), "name", None)
            if name and name not in types_found:
                types_found.append(name)
    except Exception:
        pass   # overview may be empty — that's fine
    return types_found


def _utc_now() -> str:
    from datetime import datetime, timezone
    return datetime.now(timezone.utc).isoformat()
