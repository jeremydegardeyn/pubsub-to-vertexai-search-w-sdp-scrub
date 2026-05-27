#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Run the pipeline locally using DirectRunner for development / smoke testing.
# Requires application default credentials:
#   gcloud auth application-default login
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

PROJECT="${PROJECT:-strongsville-city-schools}"
REGION="${REGION:-us-east1}"
SUBSCRIPTION="${SUBSCRIPTION:-projects/${PROJECT}/subscriptions/text-ingest-dataflow-sub}"

# Grab DLP template names from Terraform outputs (run after terraform apply)
INSPECT_TEMPLATE="${INSPECT_TEMPLATE:-$(
  terraform -chdir=terraform output -raw dlp_inspect_template 2>/dev/null \
    || echo "projects/${PROJECT}/locations/${REGION}/inspectTemplates/us-pii-inspect"
)}"

DEIDENTIFY_TEMPLATE="${DEIDENTIFY_TEMPLATE:-$(
  terraform -chdir=terraform output -raw dlp_deidentify_template 2>/dev/null \
    || echo "projects/${PROJECT}/locations/${REGION}/deidentifyTemplates/us-pii-deidentify"
)}"

python -m pipeline.main \
  --runner DirectRunner \
  --project "${PROJECT}" \
  --region "${REGION}" \
  --pubsub-subscription "${SUBSCRIPTION}" \
  --dlp-inspect-template "${INSPECT_TEMPLATE}" \
  --dlp-deidentify-template "${DEIDENTIFY_TEMPLATE}" \
  --bq-dataset embeddings \
  --bq-table text_embeddings \
  "$@"
