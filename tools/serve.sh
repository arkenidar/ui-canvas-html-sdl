#!/usr/bin/env sh
# Serve the repo root so the HTML demo can fetch demos/*.json (single source of truth).
# Then open:  http://localhost:8000/html/tests/text-areas.html
set -e
cd "$(dirname "$0")/.."
exec python3 -m http.server "${PORT:-8000}"
