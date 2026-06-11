#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────────
# ArvanCloud CDN cache purge (templated).
#
# Why: the landings are Next.js static exports (output:'export' + trailing
# slash), so each route ships an RSC payload at <route>/index.txt. After a
# redeploy the CDN can serve a STALE HTML/JS document together with a FRESH
# index.txt (or vice versa); the client router can't reconcile them and
# hard-navigates to the raw /<route>/index.txt. Purging on deploy closes that
# skew window.
#
# Resolution:  ARVAN_API_KEY (env)  ->  deploy/targets/arvan-write-key
#              DOMAIN        (env)  ->  defaults to airachat.ir
# ──────────────────────────────────────────────────────────────────────────
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
first_line() { grep -vE '^\s*#|^\s*$' "$1" 2>/dev/null | head -1 | tr -d '[:space:]'; }

ARVAN_API_KEY="${ARVAN_API_KEY:-$(first_line "$ROOT/deploy/targets/arvan-write-key")}"
DOMAIN="${DOMAIN:-airachat.ir}"

if [[ -z "${ARVAN_API_KEY:-}" || "$ARVAN_API_KEY" == "00000000-0000-0000-0000-000000000000" ]]; then
  echo "ERROR: set ARVAN_API_KEY (env) or fill deploy/targets/arvan-write-key with the real WRITE key." >&2
  exit 1
fi

API="https://napi.arvancloud.ir/cdn/4.0/domains/${DOMAIN}/caching/purge"

# IMPORTANT write-API quirk: the ArvanCloud API-WAF answers a rejected body
# with a 302 redirect to the napi root. cURL must NOT follow it (no -L), or
# you'll get a misleading 200 from the redirect target instead of the real
# error. We therefore do a single non-redirecting POST and inspect the status.
status="$(curl -sS -o /tmp/arvan-purge-resp.json -w '%{http_code}' \
  --request POST "$API" \
  --header "Authorization: Apikey ${ARVAN_API_KEY}" \
  --header "Content-Type: application/json" \
  --data '{"purge":"all"}')"

if [[ "$status" == "302" ]]; then
  echo "ERROR: 302 from purge API — the API-WAF rejected the request body. Check the key/headers." >&2
  exit 1
fi
if [[ "$status" != "200" ]]; then
  echo "ERROR: purge returned HTTP $status:" >&2
  cat /tmp/arvan-purge-resp.json >&2; echo >&2
  exit 1
fi

echo ">> CDN cache purged for ${DOMAIN}."
