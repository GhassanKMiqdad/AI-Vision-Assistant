# AI Vision Assistant — API image (FastAPI + AI engine + Tesseract ara/eng).
# Build from the repository root:
#   docker build -f infrastructure/docker/api.Dockerfile -t ava-api .
# Ubuntu LTS base: long security support, and Tesseract 5 + ara/eng are first-class packages.
FROM ubuntu:24.04 AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/app/.venv \
    UV_PYTHON=/usr/bin/python3.12 \
    UV_PYTHON_DOWNLOADS=never \
    DEBIAN_FRONTEND=noninteractive

# Tesseract with Arabic + English models (Apache-2.0), all from Debian packages.
# Optional build secret `ca`: an extra CA bundle for TLS-intercepting corporate proxies
#   docker build --secret id=ca,src=/path/to/ca-bundle.crt ...   (omit it elsewhere)
RUN --mount=type=secret,id=ca,required=false \
    if [ -f /run/secrets/ca ]; then export PIP_CERT=/run/secrets/ca; fi \
 && apt-get update \
 && apt-get install -y --no-install-recommends python3.12 python3.12-venv ca-certificates \
      tesseract-ocr tesseract-ocr-ara tesseract-ocr-eng \
 && rm -rf /var/lib/apt/lists/* \
 && python3.12 -m venv /opt/uv && /opt/uv/bin/pip install --no-cache-dir "uv>=0.5,<1" \
 && ln -s /opt/uv/bin/uv /usr/local/bin/uv

WORKDIR /app

# Dependency layer first (cached unless the lockfile or manifests change).
COPY pyproject.toml uv.lock ./
COPY ai/pyproject.toml ai/pyproject.toml
COPY services/api/pyproject.toml services/api/pyproject.toml
RUN --mount=type=secret,id=ca,required=false \
    if [ -f /run/secrets/ca ]; then export SSL_CERT_FILE=/run/secrets/ca; fi \
 && mkdir -p ai/ava_ai services/api/ava_api \
 && touch ai/ava_ai/__init__.py services/api/ava_api/__init__.py \
 && uv sync --frozen --no-dev --package ava-api --no-install-workspace

# Application code.
COPY ai/ava_ai ai/ava_ai
COPY services/api/ava_api services/api/ava_api
COPY services/api/migrations services/api/migrations
COPY services/api/alembic.ini services/api/alembic.ini
RUN --mount=type=secret,id=ca,required=false \
    if [ -f /run/secrets/ca ]; then export SSL_CERT_FILE=/run/secrets/ca; fi \
 && uv sync --frozen --no-dev --package ava-api

RUN useradd --system --uid 10001 --home /nonexistent ava \
 && mkdir -p /data/storage && chown -R ava /data
USER ava

ENV PATH=/app/.venv/bin:$PATH \
    AVA_ENV=prod \
    AVA_STORAGE_DIR=/data/storage

WORKDIR /app/services/api
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=5 \
  CMD python3 -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/api/v1/ready').status==200 else 1)"

# Apply migrations, then serve. ONE worker by default: rate limits and the PDF lock are
# in-process, so N workers would multiply every documented quota by N. Scale out only
# after moving limits to a shared store (see DEPLOYMENT_GUIDE.md). Client IPs come from
# the app's own trusted-proxy validation (AVA_TRUSTED_PROXIES), not uvicorn's.
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn ava_api.main:app --host 0.0.0.0 --port 8000 --workers ${WEB_CONCURRENCY:-1}"]
