"""
Shared constants, BigQuery table schemas, and PII info-type lists.
"""

# ── Vertex AI Embedding model ─────────────────────────────────────────────────
EMBEDDING_MODEL  = "text-embedding-004"   # 768-dim; also supports 256 / custom dims
EMBEDDING_DIM    = 768
MAX_BATCH_SIZE   = 250     # hard limit per Vertex AI embeddings API call
MAX_RETRIES      = 4
RETRY_BASE_DELAY = 1.0     # seconds; doubles on each retry (exponential back-off)

# ── US PII info types for Cloud Sensitive Data Protection (DLP) ───────────────
US_PII_INFO_TYPES = [
    "PERSON_NAME",
    "EMAIL_ADDRESS",
    "PHONE_NUMBER",
    "US_SOCIAL_SECURITY_NUMBER",
    "DATE_OF_BIRTH",
    "STREET_ADDRESS",
    "US_DRIVERS_LICENSE_NUMBER",
    "US_PASSPORT",
    "CREDIT_CARD_NUMBER",
    "US_BANK_ROUTING_MICR",
    "US_INDIVIDUAL_TAXPAYER_IDENTIFICATION_NUMBER",
    "IP_ADDRESS",
    "MEDICAL_RECORD_NUMBER",
]

# ── BigQuery: main embeddings table ──────────────────────────────────────────
EMBEDDINGS_TABLE_SCHEMA = {
    "fields": [
        # Primary key — uuid assigned at ingest time (or from source message)
        {"name": "id",              "type": "STRING",    "mode": "REQUIRED"},
        # De-identified text (PII already scrubbed before this field is populated)
        {"name": "source_text",     "type": "STRING",    "mode": "REQUIRED"},
        # ARRAY<FLOAT64> — BigQuery VECTOR_SEARCH operates natively on REPEATED FLOAT64
        {"name": "embedding",       "type": "FLOAT64",   "mode": "REPEATED"},
        # Arbitrary JSON metadata forwarded from the source message
        {"name": "metadata",        "type": "JSON",      "mode": "NULLABLE"},
        {"name": "embedding_model", "type": "STRING",    "mode": "REQUIRED"},
        # DLP audit fields
        {"name": "pii_scrubbed",    "type": "BOOL",      "mode": "REQUIRED"},
        # JSON array of detected info-type names, e.g. ["EMAIL_ADDRESS","PHONE_NUMBER"]
        {"name": "pii_types_found", "type": "STRING",    "mode": "NULLABLE"},
        {"name": "created_at",      "type": "TIMESTAMP", "mode": "REQUIRED"},
        {"name": "pubsub_msg_id",   "type": "STRING",    "mode": "NULLABLE"},
    ]
}

# ── BigQuery: dead-letter table ───────────────────────────────────────────────
DEAD_LETTER_TABLE_SCHEMA = {
    "fields": [
        # Which pipeline stage produced this record: parse | dlp | embed
        {"name": "stage",      "type": "STRING",    "mode": "REQUIRED"},
        {"name": "raw",        "type": "STRING",    "mode": "NULLABLE"},
        {"name": "error",      "type": "STRING",    "mode": "NULLABLE"},
        {"name": "logged_at",  "type": "TIMESTAMP", "mode": "REQUIRED"},
    ]
}
