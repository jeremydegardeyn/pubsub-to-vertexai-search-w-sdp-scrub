variable "project_id" {
  description = "GCP project ID"
  type        = string
  default     = "strongsville-city-schools"
}

variable "region" {
  description = "Primary GCP region for all resources (GCP equivalent of AWS us-east-1)"
  type        = string
  default     = "us-east1"
}

variable "dataflow_bucket" {
  description = "Existing GCS bucket used for Dataflow temp/staging artefacts"
  type        = string
  default     = "scs-dataflow"
}

variable "vector_search_bucket" {
  description = "New GCS bucket to store Vertex AI Vector Search index data"
  type        = string
  default     = "scs-text-embeddings-index"
}

variable "pubsub_topic" {
  description = "Name of the Pub/Sub topic that receives raw text messages"
  type        = string
  default     = "text-ingest"
}

variable "pubsub_subscription" {
  description = "Name of the Pub/Sub push subscription consumed by Dataflow"
  type        = string
  default     = "text-ingest-dataflow-sub"
}

variable "bq_dataset" {
  description = "BigQuery dataset for embeddings and dead-letter tables"
  type        = string
  default     = "embeddings"
}

variable "bq_table" {
  description = "BigQuery table name for the main embeddings table"
  type        = string
  default     = "text_embeddings"
}

variable "embedding_dim" {
  description = "Dimension of the embedding vectors (768 for text-embedding-004)"
  type        = number
  default     = 768
}

variable "dataflow_sa_name" {
  description = "Name (not full email) of the Dataflow worker service account"
  type        = string
  default     = "dataflow-embeddings-sa"
}

variable "vector_search_index_display_name" {
  description = "Display name for the Vertex AI Vector Search index"
  type        = string
  default     = "text-embeddings-index"
}

variable "vector_search_endpoint_display_name" {
  description = "Display name for the Vertex AI Vector Search index endpoint"
  type        = string
  default     = "text-embeddings-endpoint"
}

variable "vector_search_deployed_index_id" {
  description = "ID assigned to the deployed index within the endpoint"
  type        = string
  default     = "text_embeddings_deployed"
}
