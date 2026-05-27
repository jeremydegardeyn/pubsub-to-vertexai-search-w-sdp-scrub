"""
setup.py — tells Dataflow how to package this pipeline for distribution to workers.

Dataflow workers receive a source distribution of this package and install it,
ensuring the pipeline/ module tree is available at runtime.
"""

import setuptools

setuptools.setup(
    name             = "pubsub-to-vertexai-search-w-sdp-scrub",
    version          = "1.0.0",
    description      = "Streaming Beam pipeline: Pub/Sub → SDP PII scrub → Vertex AI embeddings → BigQuery / Vector Search",
    packages         = setuptools.find_packages(),
    python_requires  = ">=3.10",
    install_requires = [
        "apache-beam[gcp]==2.56.0",
        "google-cloud-aiplatform>=1.51.0",
        "vertexai>=1.51.0",
        "google-cloud-bigquery>=3.19.0",
        "google-cloud-bigquery-storage>=2.24.0",
        "google-cloud-dlp>=3.19.0",
        "google-api-core>=2.15.0",
    ],
)
