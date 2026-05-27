variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "vector_search_bucket" {
  description = "Name of the GCS bucket to create for Vector Search index data"
  type        = string
}
