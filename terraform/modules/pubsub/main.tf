resource "google_pubsub_topic" "text_ingest" {
  project = var.project_id
  name    = var.topic_name

  message_retention_duration = "86600s"  # ~24 hours

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

resource "google_pubsub_subscription" "dataflow_sub" {
  project = var.project_id
  name    = var.subscription_name
  topic   = google_pubsub_topic.text_ingest.id

  # Dataflow streaming reads require ack deadline >= 60s
  ack_deadline_seconds = 120

  # Retain unacknowledged messages for 7 days
  message_retention_duration = "604800s"

  # Exponential backoff for redelivery
  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  labels = {
    pipeline   = "pubsub-to-vertexai-search"
    managed-by = "terraform"
  }
}

# Grant the Dataflow SA permission to subscribe
resource "google_pubsub_subscription_iam_member" "dataflow_subscriber" {
  project      = var.project_id
  subscription = google_pubsub_subscription.dataflow_sub.name
  role         = "roles/pubsub.subscriber"
  member       = "serviceAccount:${var.dataflow_sa_email}"
}
