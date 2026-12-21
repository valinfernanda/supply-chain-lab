"""A tiny web service: the thing this project builds, signs and runs.

The interesting part of this repository is NOT this code. It is the pipeline that builds
the image and the cluster that checks the image before running it. So the app stays
small on purpose: two endpoints, no database.
"""

import os

from fastapi import FastAPI

app = FastAPI(title="supply-chain-lab")


@app.get("/health")
def health() -> dict[str, str]:
    """Liveness check, used by the Docker HEALTHCHECK and (later) Kubernetes probes."""
    return {"status": "ok"}


@app.get("/version")
def version() -> dict[str, str]:
    """Which build is running.

    APP_VERSION and GIT_SHA are baked into the image at build time (Dockerfile ARG -> ENV).
    Later, the image signature and provenance prove the same commit, so you can compare.
    Run outside Docker, they fall back to "dev" / "unknown".
    """
    return {
        "version": os.environ.get("APP_VERSION", "dev"),
        "commit": os.environ.get("GIT_SHA", "unknown"),
    }
