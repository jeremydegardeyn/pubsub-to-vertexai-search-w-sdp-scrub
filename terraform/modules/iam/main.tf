# Service account used by Dataflow worker VMs and the Dataflow control plane.

resource "google_service_account" "dataflow_sa" {
  project      = var.project_id
  account_id   = var.dataflow_sa_name
  display_name = "Dataflow Embeddings Pipeline Worker"
  description  = "Used by Dataflow workers for the pubsub-to-vertexai-search pipeline"
}

# ── Project-level IAM roles ───────────────────────────────────────────────────

locals {
  project_roles = [
    "roles/dataflow.worker",           # run Dataflow jobs
    "roles/bigquery.dataEditor",       # write rows to BQ tables
    "roles/bigquery.jobUser",          # create BQ jobs (Storage Write API)
    "roles/pubsub.subscriber",         # consume messages from the subscription
    "roles/pubsub.viewer",             # read subscription metadata
    "roles/aiplatform.user",           # call Vertex AI embeddings + Vector Search
    "roles/dlp.user",                  # call Sensitive Data Protection API
    "roles/dlp.inspectTemplatesReader",# read DLP inspect templates
    "roles/dlp.deidentifyTemplatesReader", # read DLP deidentify templates
  ]
}

resource "google_project_iam_member" "dataflow_sa_roles" {
  for_each = toset(local.project_roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.dataflow_sa.email}"
}

# ── GCS bucket-level roles ────────────────────────────────────────────────────

# Access to existing Dataflow temp/staging bucket
resource "google_storage_bucket_iam_member" "dataflow_bucket_access" {
  bucket = var.dataflow_bucket
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.dataflow_sa.email}"
}

# Access to new Vector Search data bucket
resource "google_storage_bucket_iam_member" "vector_search_bucket_access" {
  bucket = var.vector_search_bucket
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.dataflow_sa.email}"
}

# ── Allow the Dataflow service agent to impersonate the worker SA ─────────────
data "google_project" "project" {
  project_id = var.project_id
}

resource "google_service_account_iam_member" "dataflow_agent_act_as" {
  service_account_id = google_service_account.dataflow_sa.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:service-${data.google_project.project.number}@dataflow-service-producer-prod.iam.gserviceaccount.com"
}
