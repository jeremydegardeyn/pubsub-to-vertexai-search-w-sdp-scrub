output "topic_name" {
  value = google_pubsub_topic.text_ingest.id
}

output "subscription_name" {
  description = "Full subscription resource name for use with --pubsub-subscription"
  value       = google_pubsub_subscription.dataflow_sub.id
}
