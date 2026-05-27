#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Submit the pipeline to Google Cloud Dataflow.
# Run `terraform apply` first — this script reads outputs from Terraform.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT="${PROJECT:-strongsville-city-schools}"
REGION="${REGION:-us-east1}"

echo "▶ Reading Terraform outputs..."
TF_OUTPUT=$(terraform -chdir=terraform output -json)

SUBSCRIPTION=$(echo "$TF_OUTPUT"          | python3 -c "import sys,json; print(json.load(sys.stdin)['pubsub_subscription']['value'])")
INSPECT_TPL=$(echo "$TF_OUTPUT"           | python3 -c "import sys,json; print(json.load(sys.stdin)['dlp_inspect_template']['value'])")
DEIDENTIFY_TPL=$(echo "$TF_OUTPUT"        | python3 -c "import sys,json; print(json.load(sys.stdin)['dlp_deidentify_template']['value'])")
VS_ENDPOINT=$(echo "$TF_OUTPUT"           | python3 -c "import sys,json; print(json.load(sys.stdin)['vector_search_endpoint_id']['value'])")
VS_DEPLOYED=$(echo "$TF_OUTPUT"           | python3 -c "import sys,json; print(json.load(sys.stdin)['vector_search_deployed_index_id']['value'])")
SA_EMAIL=$(echo "$TF_OUTPUT"              | python3 -c "import sys,json; print(json.load(sys.stdin)['dataflow_sa_email']['value'])")

echo "▶ Submitting Dataflow job..."
python -m pipeline.main \
  --runner DataflowRunner \
  --project "${PROJECT}" \
  --region "${REGION}" \
  --pubsub-subscription "${SUBSCRIPTION}" \
  --dlp-inspect-template "${INSPECT_TPL}" \
  --dlp-deidentify-template "${DEIDENTIFY_TPL}" \
  --bq-dataset embeddings \
  --bq-table text_embeddings \
  --vector-search-endpoint "${VS_ENDPOINT}" \
  --vector-search-deployed-index "${VS_DEPLOYED}" \
  --service-account "${SA_EMAIL}" \
  --temp-location "gs://scs-dataflow/tmp" \
  --staging-location "gs://scs-dataflow/staging" \
  --num-workers 2 \
  --max-workers 20 \
  "$@"

echo "✓ Dataflow job submitted. Monitor at: https://console.cloud.google.com/dataflow/jobs?project=${PROJECT}"
