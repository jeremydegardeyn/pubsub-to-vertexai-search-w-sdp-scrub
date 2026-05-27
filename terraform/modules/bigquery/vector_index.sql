-- Run this once after the first rows have landed in the embeddings table.
-- BigQuery will backfill the index and keep it updated automatically.
--
-- Replace PROJECT / DATASET / TABLE if you changed the defaults.

-- Uses DOT_PRODUCT to match the Vertex AI Vector Search index distance measure.
-- text-embedding-004 vectors are unit L2-normalized, so dot-product == cosine similarity.
CREATE VECTOR INDEX IF NOT EXISTS idx_embedding
ON `strongsville-city-schools.embeddings.text_embeddings`(embedding)
OPTIONS (
  distance_type = 'DOT_PRODUCT',  -- matches Vertex AI index; equivalent to COSINE for unit-norm vectors
  index_type    = 'IVF'
);

-- ── Sample nearest-neighbour query ────────────────────────────────────────────
-- Replace the query_embedding array with a real 768-float vector from your decoder model.
-- Higher distance score = more similar (DOT_PRODUCT is a similarity, not a distance).

SELECT
  base.id,
  base.source_text,
  base.pii_types_found,
  base.created_at,
  distance   -- range [-1, 1]; order DESC for most similar first
FROM
  VECTOR_SEARCH(
    TABLE `strongsville-city-schools.embeddings.text_embeddings`,
    'embedding',
    (
      -- Inline query vector (768 floats) — replace with your decoder output
      SELECT [0.021, -0.043, /* ... 765 more floats ... */ 0.017] AS embedding
    ),
    top_k         => 10,
    distance_type => 'DOT_PRODUCT'
  )
ORDER BY distance DESC;  -- DESC because higher dot-product = more similar
