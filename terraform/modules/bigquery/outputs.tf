output "dataset_id" {
  value = google_bigquery_dataset.embeddings.dataset_id
}

output "table_id" {
  value = google_bigquery_table.embeddings.table_id
}

output "dead_letter_table_id" {
  value = google_bigquery_table.dead_letter.table_id
}
