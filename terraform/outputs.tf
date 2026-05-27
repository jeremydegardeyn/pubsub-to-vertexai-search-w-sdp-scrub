output "dataflow_sa_email" {
  description = "Dataflow worker service account — pass to --service-account"
  value       = module.iam.dataflow_sa_email
}

output "pubsub_subscription" {
  description = "Full Pub/Sub subscription name — pass to --pubsub-subscription"
  value       = module.pubsub.subscription_name
}

output "dlp_inspect_template" {
  description = "Full DLP inspect template name — pass to --dlp-inspect-template"
  value       = module.dlp.inspect_template_name
}

output "dlp_deidentify_template" {
  description = "Full DLP deidentify template name — pass to --dlp-deidentify-template"
  value       = module.dlp.deidentify_template_name
}

output "vector_search_index_id" {
  description = "Vertex AI Vector Search index resource name"
  value       = module.vertex_ai.index_id
}

output "vector_search_endpoint_id" {
  description = "Vertex AI Vector Search endpoint resource name — pass to --vector-search-endpoint"
  value       = module.vertex_ai.endpoint_id
}

output "vector_search_deployed_index_id" {
  description = "Deployed index ID — pass to --vector-search-deployed-index"
  value       = var.vector_search_deployed_index_id
}

output "bigquery_table" {
  description = "BigQuery embeddings table (PROJECT:DATASET.TABLE)"
  value       = "${var.project_id}:${var.bq_dataset}.${var.bq_table}"
}

output "dataflow_run_command" {
  description = "Ready-to-run Dataflow launch command (copy-paste after terraform apply)"
  sensitive   = false
  value       = <<-EOT
    python -m pipeline.main \
      --project=${var.project_id} \
      --region=${var.region} \
      --pubsub-subscription=${module.pubsub.subscription_name} \
      --dlp-inspect-template=${module.dlp.inspect_template_name} \
      --dlp-deidentify-template=${module.dlp.deidentify_template_name} \
      --bq-dataset=${var.bq_dataset} \
      --bq-table=${var.bq_table} \
      --vector-search-endpoint=${module.vertex_ai.endpoint_id} \
      --vector-search-deployed-index=${var.vector_search_deployed_index_id} \
      --service-account=${module.iam.dataflow_sa_email}
  EOT
}
