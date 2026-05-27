output "inspect_template_name" {
  description = "Full resource name — pass to --dlp-inspect-template"
  value       = google_data_loss_prevention_inspect_template.us_pii.name
}

output "deidentify_template_name" {
  description = "Full resource name — pass to --dlp-deidentify-template"
  value       = google_data_loss_prevention_deidentify_template.us_pii.name
}
