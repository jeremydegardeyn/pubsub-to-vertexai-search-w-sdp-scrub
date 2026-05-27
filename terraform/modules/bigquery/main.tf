resource "google_bigquery_dataset" "embeddings" {
  project    = var.project_id
  dataset_id = var.dataset_id
  location   = var.region

  description = "Text embeddings produced by the pubsub-to-vertexai-search Dataflow pipeline"

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# ── Main embeddings table ─────────────────────────────────────────────────────

resource "google_bigquery_table" "embeddings" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.embeddings.dataset_id
  table_id            = var.table_id
  deletion_protection = false

  schema = jsonencode([
    { name = "id",              type = "STRING",    mode = "REQUIRED",  description = "Record UUID" },
    { name = "source_text",     type = "STRING",    mode = "REQUIRED",  description = "De-identified source text" },
    { name = "embedding",       type = "FLOAT64",   mode = "REPEATED",  description = "768-dim embedding vector (text-embedding-004)" },
    { name = "metadata",        type = "JSON",      mode = "NULLABLE",  description = "Pass-through JSON metadata from source message" },
    { name = "embedding_model", type = "STRING",    mode = "REQUIRED",  description = "Vertex AI model used for embedding" },
    { name = "pii_scrubbed",    type = "BOOL",      mode = "REQUIRED",  description = "True when SDP de-identification was applied" },
    { name = "pii_types_found", type = "STRING",    mode = "NULLABLE",  description = "JSON array of PII info-type names detected, e.g. [\"EMAIL_ADDRESS\"]" },
    { name = "created_at",      type = "TIMESTAMP", mode = "REQUIRED",  description = "UTC timestamp when the embedding was generated" },
    { name = "pubsub_msg_id",   type = "STRING",    mode = "NULLABLE",  description = "Original Pub/Sub message ID for deduplication" },
  ])

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# ── Dead-letter table ─────────────────────────────────────────────────────────

resource "google_bigquery_table" "dead_letter" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.embeddings.dataset_id
  table_id            = "${var.table_id}_dead_letter"
  deletion_protection = false

  schema = jsonencode([
    { name = "stage",     type = "STRING",    mode = "REQUIRED", description = "Pipeline stage that produced the error: parse | dlp | embed" },
    { name = "raw",       type = "STRING",    mode = "NULLABLE", description = "Raw message or text that failed processing" },
    { name = "error",     type = "STRING",    mode = "NULLABLE", description = "Error message" },
    { name = "logged_at", type = "TIMESTAMP", mode = "REQUIRED", description = "UTC timestamp when the error was logged" },
  ])

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# ── BigQuery IAM ──────────────────────────────────────────────────────────────

resource "google_bigquery_dataset_iam_member" "dataflow_editor" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.embeddings.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = "serviceAccount:${var.dataflow_sa_email}"
}
