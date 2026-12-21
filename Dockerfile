# syntax=docker/dockerfile:1
#
# Multi-stage build (same pattern as devops-project/app/Dockerfile):
#   builder -> installs runtime libraries into a virtual env (/opt/venv)
#   test    -> builder + test tools + code; runs ruff and pytest      (docker build --target test)
#   runtime -> clean base + the venv + the code only; what we ship   (default, last stage)
#
# Base image pinned by DIGEST (@sha256:...), not only by tag: a tag can be moved to a
# different image, a digest cannot. Same idea as the signature later: "exactly this image".
ARG PYTHON_BASE_IMAGE=python:3.13-slim@sha256:608ead88b4be5e5f73e861b3fc7cc07076c9565a907051140a252e4d7be36534

# ---------------------------------------------------------------------------
FROM ${PYTHON_BASE_IMAGE} AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_ROOT_USER_ACTION=ignore

# A venv we can copy as ONE folder into the runtime stage. --without-pip: the venv
# doesn't need its own pip; we install into it with the base image's pip (--python).
RUN python -m venv --without-pip /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt /tmp/requirements.txt
RUN /usr/local/bin/pip --python /opt/venv/bin/python install -r /tmp/requirements.txt

# ---------------------------------------------------------------------------
FROM builder AS test

COPY requirements-dev.txt /tmp/requirements-dev.txt
RUN /usr/local/bin/pip --python /opt/venv/bin/python install -r /tmp/requirements-dev.txt

WORKDIR /src
COPY . .
CMD ["sh", "-c", "ruff check . && ruff format --check . && pytest -v"]

# ---------------------------------------------------------------------------
FROM ${PYTHON_BASE_IMAGE} AS runtime

# Build info, passed in with --build-arg (the CI pipeline will fill these in Step 2).
ARG APP_VERSION=dev
ARG GIT_SHA=unknown

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=${APP_VERSION} \
    GIT_SHA=${GIT_SHA}

# Standard OCI labels: metadata stored IN the image (docker inspect shows them).
LABEL org.opencontainers.image.title="supply-chain-lab" \
      org.opencontainers.image.version="${APP_VERSION}" \
      org.opencontainers.image.revision="${GIT_SHA}"

# - install Debian security fixes released AFTER the base image was built. Without this,
#   Trivy found 12 fixable HIGH/CRITICAL CVEs (openssl, zlib, libc, ...) on 2026-12-21, so
#   the CI gate would fail (docs/02-ci.md). Changing the date forces Docker to redo this layer.
# - remove pip: the running app never installs anything, so pip is only attack surface
# - create a non-root user with a fixed numeric id (Kubernetes rules in Step 10 check this)
ARG SECURITY_UPDATES_DATE=2026-12-21
RUN echo "Debian security updates as of ${SECURITY_UPDATES_DATE}" \
 && apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/* \
 && /usr/local/bin/python -m pip uninstall -y pip \
 && groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

WORKDIR /srv
COPY --from=builder /opt/venv /opt/venv
COPY app ./app

USER 10001
EXPOSE 8000

HEALTHCHECK --interval=15s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2).status == 200 else 1)"]

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
