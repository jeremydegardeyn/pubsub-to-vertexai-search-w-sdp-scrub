"""
Step 1 — Parse raw Pub/Sub messages into structured dicts.

Expected message payload (JSON-encoded bytes):
    {
        "id":       "<optional>",   // uuid generated if absent
        "text":     "<required>",   // the text to embed
        "metadata": { ... }         // optional pass-through metadata
    }

Messages that cannot be parsed, or that lack a text field, are routed to the
'dead_letter' tagged output so they are never silently dropped.
"""

import json
import logging
import uuid
from typing import Dict, Iterator

import apache_beam as beam

logger = logging.getLogger(__name__)


class ParsePubSubMessageFn(beam.DoFn):
    """Deserialise a PubsubMessage into a plain dict ready for DLP scrubbing."""

    DEAD_LETTER = "dead_letter"

    def process(
        self, message: beam.io.gcp.pubsub.PubsubMessage
    ) -> Iterator[Dict]:
        # ── JSON decode ───────────────────────────────────────────────────────
        try:
            payload = json.loads(message.data.decode("utf-8"))
        except (json.JSONDecodeError, UnicodeDecodeError) as exc:
            logger.error("JSON decode error: %s | raw bytes: %s", exc, message.data[:200])
            yield beam.pvalue.TaggedOutput(
                self.DEAD_LETTER,
                {
                    "stage":     "parse",
                    "raw":       message.data.decode("utf-8", errors="replace"),
                    "error":     f"JSON decode: {exc}",
                    "logged_at": _utc_now(),
                },
            )
            return

        # ── Validate required field ───────────────────────────────────────────
        text = (
            payload.get("text")
            or payload.get("content")
            or payload.get("body")
        )
        if not text or not str(text).strip():
            logger.warning("Message has no text field — routing to dead-letter: %s", payload)
            yield beam.pvalue.TaggedOutput(
                self.DEAD_LETTER,
                {
                    "stage":     "parse",
                    "raw":       json.dumps(payload),
                    "error":     "missing or empty text field",
                    "logged_at": _utc_now(),
                },
            )
            return

        yield {
            "id":            payload.get("id") or str(uuid.uuid4()),
            "text":          str(text).strip(),
            "metadata":      json.dumps(payload.get("metadata") or {}),
            "pubsub_msg_id": getattr(message, "message_id", None),
        }


def _utc_now() -> str:
    from datetime import datetime, timezone
    return datetime.now(timezone.utc).isoformat()
