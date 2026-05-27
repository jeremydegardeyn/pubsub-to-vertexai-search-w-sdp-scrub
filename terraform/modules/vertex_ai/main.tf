# ── Vertex AI Vector Search ───────────────────────────────────────────────────
#
# IMPORTANT: Index creation takes 30-60 minutes.
#            Deploying the index to an endpoint takes an additional 30-60 minutes.
#            Run `terraform apply` and expect up to 2 hours for full provisioning.
#
# After apply completes, the deployed index ID is output as:
#   vector_search_deployed_index_id
# Pass it to the pipeline via --vector-search-deployed-index

# ── 1. Vector Search Index ────────────────────────────────────────────────────

resource "google_vertex_ai_index" "embeddings" {
  provider     = google-beta
  project      = var.project_id
  region       = var.region
  display_name = var.index_display_name
  description  = "Streaming text embedding index for pubsub-to-vertexai-search pipeline"

  metadata {
    # Point to the placeholder we created in the storage module
    contents_delta_uri = "gs://${var.vector_search_bucket}/initial/"

    config {
      dimensions                  = var.embedding_dim
      approximate_neighbors_count = 150

      # DOT_PRODUCT_DISTANCE is used instead of COSINE_DISTANCE because:
      #   1. COSINE_DISTANCE requires feature_norm_type = "UNIT_L2_NORM" which
      #      is not exposed in the Terraform google-beta provider, causing a 400.
      #   2. text-embedding-004 vectors are already unit L2-normalized, so
      #      dot-product distance is mathematically identical to cosine similarity.
      #      Scores will be in [-1, 1]; higher = more similar.
      distance_measure_type = "DOT_PRODUCT_DISTANCE"

      algorithm_config {
        tree_ah_config {
          leaf_node_embedding_count    = 1000
          leaf_nodes_to_search_percent = 7
        }
      }
    }
  }

  # STREAM_UPDATE enables the streaming upsert API used by the Dataflow pipeline
  index_update_method = "STREAM_UPDATE"

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# ── 2. Index Endpoint ─────────────────────────────────────────────────────────

resource "google_vertex_ai_index_endpoint" "embeddings" {
  provider     = google-beta
  project      = var.project_id
  region       = var.region
  display_name = var.endpoint_display_name
  description  = "Endpoint for querying text embeddings"

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# ── 3. Deploy Index to Endpoint ───────────────────────────────────────────────
# The google_vertex_ai_index_endpoint_deployed_index resource requires the
# google-beta provider and can take 30-60 minutes to complete.

resource "google_vertex_ai_index_endpoint_deployed_index" "embeddings" {
  provider         = google-beta
  index_endpoint   = google_vertex_ai_index_endpoint.embeddings.id
  index            = google_vertex_ai_index.embeddings.id
  deployed_index_id = var.deployed_index_id
  display_name     = "Text Embeddings Deployed Index"

  # Automatic resources: Vertex AI manages replica count based on QPS
  automatic_resources {
    min_replica_count = 2
    max_replica_count = 10
  }

  depends_on = [
    google_vertex_ai_index.embeddings,
    google_vertex_ai_index_endpoint.embeddings,
  ]
}

# ── 4. IAM: grant Dataflow SA access to the index endpoint ───────────────────

resource "google_project_iam_member" "dataflow_aiplatform_user" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${var.dataflow_sa_email}"
}
