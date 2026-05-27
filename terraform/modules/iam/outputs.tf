output "dataflow_sa_email" {
  description = "Email address of the Dataflow worker service account"
  value       = google_service_account.dataflow_sa.email
}

output "dataflow_sa_id" {
  value = google_service_account.dataflow_sa.id
}
