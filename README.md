# pubsub-to-vertexai-search-w-sdp-scrub

Streaming Apache Beam / Dataflow pipeline that ingests text from Pub/Sub, scrubs US PII using **Cloud Sensitive Data Protection** (DLP), generates vector embeddings via **Vertex AI** (`text-embedding-004`), and stores them in **BigQuery** (with `VECTOR_SEARCH` support) and optionally **Vertex AI Vector Search** for high-scale ANN retrieval.

## Pipeline Architecture

```
Pub/Sub
  │
  ▼
ParsePubSubMessageFn        — JSON decode, uuid assignment, dead-letter routing
  │
  ▼
DLPScrubFn                  — US PII de-identification via Sensitive Data Protection
  │  (replaces PII with type tokens, e.g. [EMAIL_ADDRESS])
  ▼
BatchElements               — adaptive batching (up to 250 records/call)
  │
  ▼
GenerateEmbeddingsFn        — Vertex AI text-embedding-004  (768-dim vectors)
  │
  ├──▶ BigQuery             — STORAGE_WRITE_API, VECTOR_SEARCH-ready REPEATED FLOAT64
  └──▶ Vertex AI Vector Search (optional)  — streaming upserts for low-latency ANN
```

Dead-letter records from the parse and DLP stages are written to a separate BigQuery table (`text_embeddings_dead_letter`) for inspection.

## Repository Layout

```
.
├── pipeline/
│   ├── main.py               # pipeline assembly + entry point
│   ├── options.py            # CLI args & PipelineOptions
│   ├── schemas.py            # BQ schemas, constants, PII info-type list
│   └── transforms/
│       ├── parse.py          # Step 1 — Pub/Sub message parsing
│       ├── dlp_scrub.py      # Step 2 — SDP PII de-identification
│       ├── embed.py          # Step 3 — Vertex AI embedding generation
│       └── sinks.py          # Step 4 — BigQuery + Vector Search writes
├── terraform/
│   ├── main.tf               # root module
│   ├── variables.tf          # all input variables (pre-filled with SCS defaults)
│   ├── outputs.tf            # ready-to-copy Dataflow run command
│   ├── versions.tf
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── apis/             # enable GCP APIs
│       ├── iam/              # Dataflow service account + IAM bindings
│       ├── storage/          # gs://scs-text-embeddings-index bucket
│       ├── pubsub/           # topic + subscription
│       ├── bigquery/         # dataset, tables, vector_index.sql
│       ├── dlp/              # inspect + deidentify templates
│       └── vertex_ai/        # Vector Search index, endpoint, deployed index
├── scripts/
│   ├── deploy.sh             # submit to Dataflow (reads Terraform outputs)
│   └── run_local.sh          # DirectRunner for local smoke testing
├── requirements.txt
└── setup.py
```

## GCP Project Details

| Parameter | Value |
|---|---|
| **Project** | `strongsville-city-schools` |
| **Region** | `us-east1` (GCP equivalent of AWS us-east-1) |
| **Dataflow bucket** | `gs://scs-dataflow` *(pre-existing)* |
| **Vector Search data bucket** | `gs://scs-text-embeddings-index` *(created by Terraform)* |

## Prerequisites

- Terraform ≥ 1.5
- Python ≥ 3.10
- `gcloud` CLI authenticated: `gcloud auth application-default login`
- Billing enabled on `strongsville-city-schools`

## Deployment

### 1 — Provision infrastructure

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # adjust if needed

terraform init
terraform plan
terraform apply
```

> **Note:** Vertex AI Vector Search index creation and deployment takes **up to 2 hours** in total. All other resources complete in under 5 minutes.

### 2 — Create the BigQuery vector index

After the first rows have landed, run the SQL in [`terraform/modules/bigquery/vector_index.sql`](terraform/modules/bigquery/vector_index.sql) in the BigQuery console (or via `bq query`).

### 3 — Launch the Dataflow pipeline

```bash
# Option A: convenience script (reads Terraform outputs automatically)
bash scripts/deploy.sh

# Option B: manual, using terraform outputs
terraform -chdir=terraform output dataflow_run_command
# then copy-paste the command shown
```

### 4 — Test locally

```bash
pip install -r requirements.txt
bash scripts/run_local.sh
```

## Pub/Sub Message Format

Messages published to the `text-ingest` topic must be JSON:

```json
{
    "id":       "optional-your-id",
    "text":     "The text you want embedded (required)",
    "metadata": { "source": "...", "any": "extra fields" }
}
```

- If `id` is omitted, a UUID is generated.
- `text` can also be provided under the key `content` or `body`.
- Any unparse-able or text-free messages are routed to `text_embeddings_dead_letter`.

## Querying Embeddings

### BigQuery `VECTOR_SEARCH`
```sql
SELECT base.id, base.source_text, distance
FROM VECTOR_SEARCH(
  TABLE `strongsville-city-schools.embeddings.text_embeddings`,
  'embedding',
  (SELECT [/* your 768-float query vector */] AS embedding),
  top_k         => 10,
  distance_type => 'COSINE'
)
ORDER BY distance ASC;
```

### Vertex AI Vector Search (Python)
```python
from google.cloud import aiplatform

aiplatform.init(project="strongsville-city-schools", location="us-east1")

endpoint = aiplatform.MatchingEngineIndexEndpoint(
    index_endpoint_name="projects/.../locations/us-east1/indexEndpoints/..."
)

results = endpoint.find_neighbors(
    deployed_index_id = "text_embeddings_deployed",
    queries           = [query_embedding_768_floats],
    num_neighbors     = 10,
)
```

## Detected PII Info Types

The SDP inspect template flags the following US PII categories:

| Category | Info Types |
|---|---|
| Identity | `PERSON_NAME`, `DATE_OF_BIRTH`, `US_SOCIAL_SECURITY_NUMBER`, `US_INDIVIDUAL_TAXPAYER_IDENTIFICATION_NUMBER`, `US_PASSPORT`, `US_DRIVERS_LICENSE_NUMBER` |
| Contact | `EMAIL_ADDRESS`, `PHONE_NUMBER`, `STREET_ADDRESS` |
| Financial | `CREDIT_CARD_NUMBER`, `US_BANK_ROUTING_MICR`, `IBAN_CODE` |
| Health | `MEDICAL_RECORD_NUMBER` |
| Network | `IP_ADDRESS` |

Detected spans are replaced with their type token (e.g., `[PERSON_NAME]`) before embedding. The types found per record are stored in the `pii_types_found` column for auditing.
