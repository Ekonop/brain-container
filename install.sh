#!/usr/bin/env bash
# Brain Container installer: clone (if needed) and start the brain.
# No local model is downloaded or required — the default mock provider
# works immediately; set a real provider in .env (see .env.example).
set -euo pipefail

REPO_URL="${BRAIN_CONTAINER_REPO:-https://github.com/Ekonop/brain-container.git}"
REPO_DIR="${BRAIN_CONTAINER_DIR:-$HOME/brain-container}"

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker (or a Docker-API runtime like Kiri/Podman) is required."
  echo "Install Docker: https://docs.docker.com/engine/install/"
  exit 1
fi

if [ -f "./docker-compose.yml" ] && [ -d "./apps/backend" ]; then
  REPO_DIR="$(pwd)"
elif [ ! -d "$REPO_DIR/.git" ]; then
  git clone "$REPO_URL" "$REPO_DIR"
fi

cd "$REPO_DIR"
[ -f .env ] || cp .env.example .env
docker compose up -d --build

echo
echo "Brain is starting at http://localhost:8000 (mock provider by default)."
echo "Check:  curl http://localhost:8000/health"
echo "Real answers: edit $REPO_DIR/.env (LLM_PROVIDER=ollama or"
echo "openai_compatible with your API key, plus a strong API_KEY),"
echo "then: cd $REPO_DIR && docker compose up -d"
