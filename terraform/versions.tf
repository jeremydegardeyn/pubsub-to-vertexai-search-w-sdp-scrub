terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
  }

  # Uncomment and configure to use a GCS backend for shared state:
  # backend "gcs" {
  #   bucket = "scs-dataflow"
  #   prefix = "terraform/state"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # Required for APIs (like DLP) that enforce a quota project.
  # Without this, Terraform uses Google's default ADC project (764086051850)
  # instead of your project, triggering a 403 SERVICE_DISABLED error.
  user_project_override = true
}

provider "google-beta" {
  project = var.project_id
  region  = var.region

  user_project_override = true
}
