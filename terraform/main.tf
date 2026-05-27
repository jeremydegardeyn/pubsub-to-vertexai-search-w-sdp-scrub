# ─────────────────────────────────────────────────────────────────────────────
# Root Terraform module
# Project : strongsville-city-schools
# Region  : us-east1
# ─────────────────────────────────────────────────────────────────────────────

module "apis" {
  source     = "./modules/apis"
  project_id = var.project_id
}

module "storage" {
  source               = "./modules/storage"
  project_id           = var.project_id
  region               = var.region
  vector_search_bucket = var.vector_search_bucket

  depends_on = [module.apis]
}

module "iam" {
  source           = "./modules/iam"
  project_id       = var.project_id
  region           = var.region
  dataflow_sa_name = var.dataflow_sa_name
  dataflow_bucket  = var.dataflow_bucket
  vector_search_bucket = var.vector_search_bucket

  depends_on = [module.apis, module.storage]
}

module "pubsub" {
  source              = "./modules/pubsub"
  project_id          = var.project_id
  topic_name          = var.pubsub_topic
  subscription_name   = var.pubsub_subscription
  dataflow_sa_email   = module.iam.dataflow_sa_email

  depends_on = [module.iam]
}

module "bigquery" {
  source     = "./modules/bigquery"
  project_id = var.project_id
  region     = var.region
  dataset_id = var.bq_dataset
  table_id   = var.bq_table
  dataflow_sa_email = module.iam.dataflow_sa_email

  depends_on = [module.iam]
}

module "dlp" {
  source     = "./modules/dlp"
  project_id = var.project_id
  region     = var.region

  depends_on = [module.apis]
}

module "vertex_ai" {
  source                           = "./modules/vertex_ai"
  project_id                       = var.project_id
  region                           = var.region
  vector_search_bucket             = var.vector_search_bucket
  index_display_name               = var.vector_search_index_display_name
  endpoint_display_name            = var.vector_search_endpoint_display_name
  deployed_index_id                = var.vector_search_deployed_index_id
  embedding_dim                    = var.embedding_dim
  dataflow_sa_email                = module.iam.dataflow_sa_email

  depends_on = [module.storage, module.iam]
}
