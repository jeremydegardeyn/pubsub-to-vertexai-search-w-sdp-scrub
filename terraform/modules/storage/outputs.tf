output "vector_search_bucket_name" {
  value = google_storage_bucket.vector_search_data.name
}

output "vector_search_bucket_url" {
  value = "gs://${google_storage_bucket.vector_search_data.name}"
}
