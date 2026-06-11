#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────
# Aira Infra — example deploy script (templated & scrubbed).
#
# Syncs the API source + migrations and the built SPAs/landings to your origin
# host, installs deps, runs migrations, restarts services, and purges the
# ArvanCloud CDN cache. Every host/key/proxy is a placeholder resolved from
# deploy/targets/* (gitignored) or the matching env var.
#
# This is a REFERENCE, not a turnkey script — paths assume the app lives at
# /opt/aira on the origin and the built artifacts exist locally.
#
# Resolution order (each value):
#   ORIGIN_SSH        env  ->  deploy/targets/origin-ssh
#   EGRESS_PROXY_URL  env  ->  deploy/targets/egress-proxy
#   ARVAN_API_KEY     env  ->  deploy/targets/arvan-write-key
#   COGX_GIT_URL      env  ->  (CognitiveX install source — provided to operators)
# ──────────────────────────────────────────────────────────────────────────
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

first_line() { grep -vE '^\s*#|^\s*$' "$1" 2>/dev/null | head -1 | tr -d '[:space:]'; }

ORIGIN_SSH="${ORIGIN_SSH:-$(first_line deploy/targets/origin-ssh)}"
EGRESS_PROXY_URL="${EGRESS_PROXY_URL:-$(first_line deploy/targets/egress-proxy)}"
ARVAN_API_KEY="${ARVAN_API_KEY:-$(first_line deploy/targets/arvan-write-key)}"
COGX_GIT_URL="${COGX_GIT_URL:-}"
REMOTE_DIR="${REMOTE_DIR:-/opt/aira}"
DOMAIN="${DOMAIN:-airachat.ir}"

if [[ -z "${ORIGIN_SSH:-}" || "$ORIGIN_SSH" == "user@your-origin-host" ]]; then
  echo "ERROR: set ORIGIN_SSH (env) or fill deploy/targets/origin-ssh." >&2
  exit 1
fi

RSYNC=(rsync -az --checksum -e ssh)
echo "=== Deploy to $ORIGIN_SSH ($REMOTE_DIR) ==="

# ── API source + migrations ───────────────────────────────────────────────
echo ">> API source + migrations + project files..."
"${RSYNC[@]}" --delete --exclude '__pycache__/' --exclude '*.py[cod]' \
  apps/api/src/ "$ORIGIN_SSH:$REMOTE_DIR/apps/api/src/"
"${RSYNC[@]}" --delete --exclude '__pycache__/' \
  apps/api/alembic/ "$ORIGIN_SSH:$REMOTE_DIR/apps/api/alembic/"
"${RSYNC[@]}" apps/api/pyproject.toml apps/api/uv.lock "$ORIGIN_SSH:$REMOTE_DIR/apps/api/"

# ── Built SPAs + landings → webroots (must match the nginx `root` paths) ──
for pair in \
  "apps/web/dist/:/var/www/airachat/app/" \
  "apps/admin/dist/:/var/www/airachat/admin/" \
  "apps/pay/dist/:/var/www/airachat/pay/" \
  "apps/landing/out/:/var/www/airachat/landing/" \
  "apps/airacode-landing/out/:/var/www/airacode/landing/"
do
  src="${pair%%:*}"; dst="${pair##*:}"
  if [[ -d "$src" ]]; then
    echo ">> ${src} -> ${dst}"
    ssh "$ORIGIN_SSH" "mkdir -p $dst"
    "${RSYNC[@]}" --delete "$src" "$ORIGIN_SSH:$dst"
  else
    echo ">> $src missing — skipping (build it first)" >&2
  fi
done

# ── nginx + systemd templates ─────────────────────────────────────────────
echo ">> nginx templates -> origin..."
"${RSYNC[@]}" nginx/nginx.conf      "$ORIGIN_SSH:/etc/nginx/nginx.conf"
"${RSYNC[@]}" nginx/conf.d/         "$ORIGIN_SSH:/etc/nginx/conf.d/"
"${RSYNC[@]}" nginx/snippets/       "$ORIGIN_SSH:/etc/nginx/snippets/"
"${RSYNC[@]}" systemd/aira-api.service systemd/airacode-web.service \
              systemd/airacode-runner.service "$ORIGIN_SSH:/etc/systemd/system/"
ssh "$ORIGIN_SSH" "nginx -t && systemctl reload nginx && echo '>> nginx reloaded OK'"

# ── Remote: deps, CogX engine, migrate, restart ───────────────────────────
echo ">> Install deps, migrate, restart services..."
ssh "$ORIGIN_SSH" bash -s "$REMOTE_DIR" "$EGRESS_PROXY_URL" "$COGX_GIT_URL" <<'REMOTE'
set -euo pipefail
REMOTE_DIR="$1"; EGRESS_PROXY="${2:-}"; COGX_GIT_URL="${3:-}"
API_DIR="$REMOTE_DIR/apps/api"
cd "$API_DIR"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"

# Out-of-country egress proxy for pip/uv when GitHub/PyPI is unreachable direct.
if [[ -n "$EGRESS_PROXY" ]]; then
  export HTTPS_PROXY="$EGRESS_PROXY" HTTP_PROXY="$EGRESS_PROXY"
  echo ">> Remote egress proxy set for dependency install." >&2
fi

source "$REMOTE_DIR/apps/api/.venv/bin/activate"

# CognitiveX (CogX) — Aira's proprietary persistent-cognition engine. Install
# source is provided to operators out-of-band; pass it as COGX_GIT_URL.
if ! python3 -c "import cogix" 2>/dev/null; then
  if [[ -n "$COGX_GIT_URL" ]]; then
    echo ">> Installing CognitiveX from provided source..." >&2
    pip install "$COGX_GIT_URL"
  else
    echo ">> COGX_GIT_URL not set — keeping whatever CogX is already installed." >&2
  fi
fi

# CogX embedding-dimension alignment: the engine's defaults must match the
# `vector(N)` dimension of the memories table, or recall returns empty and
# store fails with a dimension-mismatch error. Re-apply the (idempotent)
# alignment step here if your deployment ships one.

# Run migrations (load DB URL from the EnvironmentFile).
set -a; source "$REMOTE_DIR/aira-api.env"; set +a
alembic upgrade head

systemctl restart aira-api
systemctl daemon-reload
systemctl restart airacode-web airacode-runner 2>/dev/null || true
REMOTE

# ── Purge the ArvanCloud CDN so the new static export is served consistently ─
if [[ -n "${ARVAN_API_KEY:-}" && "$ARVAN_API_KEY" != "00000000-0000-0000-0000-000000000000" ]]; then
  echo ">> Purging ArvanCloud CDN cache for $DOMAIN..."
  ARVAN_API_KEY="$ARVAN_API_KEY" DOMAIN="$DOMAIN" bash deploy/arvan-purge.example.sh
else
  echo ">> No real Arvan write key — skipping CDN purge (see deploy/targets/arvan-write-key.example)." >&2
fi

echo "=== Done. ==="
