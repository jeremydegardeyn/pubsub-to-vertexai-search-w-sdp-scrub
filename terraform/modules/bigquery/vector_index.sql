-- Run this once after the first rows have landed in the embeddings table.
-- BigQuery will backfill the index and keep it updated automatically.
--
-- Replace PROJECT / DATASET / TABLE if you changed the defaults.

CREATE VECTOR INDEX IF NOT EXISTS idx_embedding
ON `strongsville-city-schools.embeddings.text_embeddings`(embedding)
OPTIONS (
  distance_type = 'COSINE',   -- options: COSINE | EUCLIDEAN | DOT_PRODUCT
  index_type    = 'IVF'
);

-- ── Sample nearest-neighbour query ────────────────────────────────────────────
-- Replace the query_embedding array with a real vector from your decoder model.

SELECT
  base.id,
  base.source_text,
  base.pii_types_found,
  base.created_at,
  distance
FROM
  VECTOR_SEARCH(
    TABLE `strongsville-city-schools.embeddings.text_embeddings`,
    'embedding',
    (
      -- Inline query vector (768 floats) — replace with your decoder output
      SELECT [0.021, -0.043, /* ... 765 more floats ... */ 0.017] AS embedding
    ),
    top_k         => 10,
    distance_type => 'COSINE'
  )
ORDER BY distance ASC;
