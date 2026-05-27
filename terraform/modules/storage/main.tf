# Creates the new GCS bucket for Vertex AI Vector Search index data.
# The existing scs-dataflow bucket is assumed to be already provisioned.

resource "google_storage_bucket" "vector_search_data" {
  name          = var.vector_search_bucket
  project       = var.project_id
  location      = upper(var.region)   # GCS uses uppercase region codes e.g. "US-EAST1"
  storage_class = "STANDARD"

  uniform_bucket_level_access = true

  versioning {
    enabled = false
  }

  lifecycle_rule {
    condition {
      age = 365
    }
    action {
      type = "Delete"
    }
  }

  labels = {
    pipeline    = "pubsub-to-vertexai-search"
    managed-by  = "terraform"
  }
}

# Placeholder object so Vertex AI has a valid contents_delta_uri to reference
# during index creation. The pipeline will upsert real data via the streaming API.
resource "google_storage_bucket_object" "index_initial_placeholder" {
  name    = "initial/.keep"
  bucket  = google_storage_bucket.vector_search_data.name
  content = "# Vertex AI Vector Search initial data directory placeholder\n"
}
