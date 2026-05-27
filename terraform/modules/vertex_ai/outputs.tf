output "index_id" {
  description = "Full Vertex AI Vector Search index resource name"
  value       = google_vertex_ai_index.embeddings.id
}

output "endpoint_id" {
  description = "Full Vertex AI Vector Search endpoint resource name — pass to --vector-search-endpoint"
  value       = google_vertex_ai_index_endpoint.embeddings.id
}

output "deployed_index_id" {
  description = "Deployed index ID — pass to --vector-search-deployed-index"
  value       = google_vertex_ai_index_endpoint_deployed_index.embeddings.deployed_index_id
}
