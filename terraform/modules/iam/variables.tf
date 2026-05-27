variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "dataflow_sa_name" {
  description = "Short name (account_id) for the Dataflow worker service account"
  type        = string
}

variable "dataflow_bucket" {
  description = "Name of the existing Dataflow temp/staging GCS bucket"
  type        = string
}

variable "vector_search_bucket" {
  description = "Name of the Vector Search data GCS bucket"
  type        = string
}
