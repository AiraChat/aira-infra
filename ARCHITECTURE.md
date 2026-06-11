<div dir="ltr">

# Architecture — Aira Iran-edge

This document explains *how* an Aira edge is shaped and *why*. It is
infrastructure-level only: no secrets, no real hosts, and no CognitiveX (CogX)
engine internals.

---

## 1. Design goals

Aira is a **premium, original Persian Cognitive AI**. Its differentiator is
**persistent cognition** — the CognitiveX (CogX) engine gives Aira real
long-term memory: she gets to know you, and she never forgets
(*آیرا تو رو می‌شناسه؛ یادشم نمی‌ره*).

That promise puts an unusual demand on infrastructure: a memory that never
forgets is only valuable if the **path to it is reliable**. So the architecture
optimizes not just the model, but the *connection*:

- **Always-on, low-latency access under Iran's network conditions** via
  in-country edge PoPs.
- **In-region data co-location** so memory recall is fast.
- **Geo-block-aware egress** so in-country services (payment, FX) and foreign
  services (some model/search providers) each take the path that actually works.
- **Origin shielding** so the host is never exposed directly.

---

## 2. The three tiers

```
   Client (web / mobile / AiraCode CLI)
        │   HTTPS / WSS
        ▼
 ┌─────────────────────────────────────────────────────────────┐
 │ EDGE — ArvanCloud CDN (in-country PoPs)                      │
 │  • TLS termination at the edge                              │
 │  • caches the Next.js static exports (landing/airacode)     │
 │  • forwards real client IP in X-Forwarded-For               │
 │  • origin shielding (origin IP not in public DNS)           │
 └─────────────────────────────────────────────────────────────┘
        │   origin-pull (TLS: /etc/nginx/ssl/origin.*)
        ▼
 ┌─────────────────────────────────────────────────────────────┐
 │ ORIGIN — nginx on <YOUR_ORIGIN_HOST>                        │
 │  vhosts: landing · app · admin · pay · airacode             │
 │  • rate-limit zones (api 30r/s, ws 5r/s)                    │
 │  • real_ip_header X-Forwarded-For                          │
 │  • default-deny (unknown Host → 444)                       │
 │  • static SPAs served from /var/www/...                    │
 │  • /api/ and /ws/ reverse-proxied to the API               │
 └─────────────────────────────────────────────────────────────┘
        │   127.0.0.1:8000
        ▼
 ┌─────────────────────────────────────────────────────────────┐
 │ APPLICATION / DATA                                          │
 │  • FastAPI / uvicorn API + chat WebSocket                  │
 │  • Postgres + pgvector  → users, chats, CogX memory vectors│
 │  • Redis                → sessions + rate-limit state       │
 │  • MinIO                → voice clips + attachments         │
 │  • payment/FX gateway sidecar (Rial/Toman)                 │
 └─────────────────────────────────────────────────────────────┘
        │
        ├── DIRECT (in-country): payment gateway, FX pollers, OTP SMS
        └── via <EGRESS_PROXY_URL> (foreign): some model/search/STT providers
```

### Edge

The ArvanCloud CDN is the only public face. It terminates visitor TLS, serves
cached static assets from in-country PoPs, and origin-pulls dynamic requests to
the origin over an origin certificate. It forwards the real client address in
`X-Forwarded-For`, which the origin trusts via `real_ip_header` so rate limits
and logs reflect actual visitors.

### Origin

A single nginx instance hosts every surface as a separate `server_name` vhost:
`landing`, `app`, `admin`, `pay`, and `airacode`. Cross-cutting concerns live in
`nginx.conf`: the two `limit_req_zone`s and the real-IP block. A
`default_server` vhost returns **444** to any unrecognized Host, so bare-IP
scans and stray domains pointed at the origin get nothing.

### Application / data

The API is FastAPI on uvicorn. Persistence:

- **Postgres + pgvector** — relational data *and* the CogX memory embeddings in
  a `vector(N)` column. Co-locating memory with the API keeps recall latency low.
- **Redis** — session state and rate-limit counters, with a hybrid AOF+RDB
  persistence policy (see `redis.conf`).
- **MinIO** — object storage for voice recordings (STT input) and chat
  attachments.
- **Payment/FX gateway** — an in-country sidecar for Rial/Toman top-ups and
  exchange-rate pricing (a stub in the dev compose).

---

## 3. Request lifecycles

| Request | Path | Notable nginx behaviour |
|---------|------|-------------------------|
| Static page / asset | CDN cache → origin static root | Hashed `/_next/static`, `/assets`, `/fonts` = `immutable`; HTML/RSC = `must-revalidate` so a redeploy is one consistent build. |
| `GET/POST /api/*` | CDN → origin → `upstream api` | `limit_req api_limit`, 30s read timeout, 50m body. |
| `/api/files/upload` | same | 50m body, **120s** read timeout (synchronous speech-to-text can take ~90s). |
| `/ws/*` chat socket | CDN → origin → API (upgrade) | `limit_req ws_limit`, **86400s** timeouts, `access_log off` (a WS handshake may carry a short-lived token in the query string — kept out of on-disk logs). |
| AiraCode `/code` | origin → AiraCode-Web :3030 | `proxy_buffering off` so the SSE event stream flushes immediately. |
| AiraCode `/api/*` | origin → `upstream api` | `proxy_buffering off`, 300s timeout for streaming `/v1/messages`. |

---

## 4. Geo-block-aware routing philosophy

Egress is **not uniform** — see `docs/geo-routing.md` for the full treatment.
In short:

- **In-country endpoints connect DIRECT.** The Rial/Toman payment gateway and FX
  pollers are reachable *only from an Iranian IP*; routing them through a foreign
  proxy gets them geo-blocked. They are kept in `NO_PROXY` and their HTTP
  clients disable proxy-trust (`trust_env=False`) so an ambient `HTTPS_PROXY`
  can't reroute them.
- **Foreign endpoints route via an optional `<EGRESS_PROXY_URL>`.** Some model,
  search, and STT providers are slow or blocked when reached directly from
  Iran; an out-of-country proxy restores access.

Combined with CDN↔origin separation (the origin host never appears in public DNS
and answers 444 to unknown Hosts), this is what makes Aira reliably reachable in
both directions.

---

## 5. Persistence & durability

- **Redis** runs a hybrid **AOF (`everysec`) + RDB snapshot** policy — durable
  enough for session/rate state, fast to restart. Config in `redis.conf`.
- **Postgres** has a `pg_isready` healthcheck and a `./backups/postgres` volume
  in the prod compose. The CogX memory vectors live here, so back it up.
- **CogX embedding-dimension alignment**: the engine's embedding width must match
  the `vector(N)` dimension of the memories column. A mismatch makes recall
  return empty and stores fail with a dimension error — the deploy step re-applies
  an idempotent alignment (engine-internal; not shipped here).

---

## 6. Cognition data path (CogX) — architecture level only

Aira's long-term memory is stored as embeddings in **Postgres/pgvector**, in the
same region as the API. Recall is a vector similarity query co-located with the
API process, which is why memory feels instant rather than round-tripping to a
distant store. The CogX engine itself (how memories are formed, consolidated,
and ranked) is **proprietary and intentionally out of scope** for this public
infra repo — only the storage substrate and its locality are documented here.

---

## 7. What's intentionally omitted

- Real origin hosts, IPs, and internal hostnames.
- All secrets, keys, JWTs, and certificate material.
- CognitiveX (CogX) engine internals and its install source.
- Private, incident-specific nginx rules (e.g. one-off domain-squat redirects) —
  the *pattern* is documented in `docs/arvan-cloud.md`, the specifics are not.

</div>
