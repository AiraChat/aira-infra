# nginx — Aira origin edge (templated)

These configs define how the Aira origin host terminates requests forwarded by
the ArvanCloud CDN and routes them to the static SPAs and the API/WS upstream.
Everything here is scrubbed: no real origin IP, no real domain locked in (the
shipped default is `airachat.ir`, which is public).

## Layout

| File | Role |
|------|------|
| `nginx.conf` | http{} wrapper: rate-limit zones, real-IP passthrough, `include conf.d/*`. |
| `conf.d/upstream.conf` | `upstream api { … }` — the FastAPI/uvicorn backend. |
| `conf.d/landing.airachat.ir.conf` | Marketing site (Next static export, cache tiers, sitemap/RSS). |
| `conf.d/app.airachat.ir.conf` | Chat SPA + `/api/` proxy + `/ws/` WebSocket + `/health`. |
| `conf.d/admin.airachat.ir.conf` | Operator dashboard SPA. |
| `conf.d/pay.airachat.ir.conf` | Rial/Toman checkout SPA. |
| `conf.d/airacode.ir.conf` | AiraCode landing + `/code` SSE proxy + `/api/` streaming proxy. |
| `conf.d/default-deny.conf` | Unknown-host guard (`default_server` → 444). |
| `snippets/security-headers.conf` | Shared security response headers. |

## How the vhosts compose

`nginx.conf` defines two `limit_req_zone`s (api 30r/s, ws 5r/s) and the
real-IP block, then includes everything in `conf.d/`. Each vhost is a separate
`server { … }` keyed by `server_name`. The `default-deny.conf` block is the
catch-all: any Host that doesn't match a named vhost (bare IP, foreign domain)
gets 444.

## ArvanCloud real-client-IP note

The CDN terminates the visitor's TLS and forwards the real client address in
`X-Forwarded-For`. The

```
set_real_ip_from 0.0.0.0/0;
real_ip_header   X-Forwarded-For;
```

block tells nginx to trust that header so rate-limit zones and logs see the
actual visitor rather than the CDN PoP. `0.0.0.0/0` trusts *any* upstream — fine
when the origin is only reachable through the CDN. If your origin is directly
reachable, tighten this to ArvanCloud's published edge ranges so a client can't
spoof `X-Forwarded-For`.

## TLS

Cert paths are `/etc/nginx/ssl/origin.{crt,key}` — mount your CDN-issued origin
cert (or a certbot cert) there. The `ssl/` directory is gitignored; never commit
cert material. See `../docs/tls.md`.

## Lint

```
make nginx-test   # runs `nginx -t` against these files in a throwaway container
```
