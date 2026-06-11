# ArvanCloud — DNS + CDN model

Aira's domains (`<YOUR_DOMAIN>`, e.g. `airachat.ir`, plus the AiraCode surface
`airacode.ir`) are served through **ArvanCloud**, an Iran-based CDN/DNS
provider. ArvanCloud gives Aira in-country edge PoPs — the reason the product
stays fast and reachable under Iran's network conditions even when foreign CDNs
are slow or blocked.

> No keys, IPs, or account identifiers appear here. Everything is a placeholder.

## Record types: proxied (orange) vs DNS-only (grey)

| Record | Mode | Why |
|--------|------|-----|
| `@`, `www`, `app`, `admin`, `pay` → `<YOUR_ORIGIN_HOST>` | **Proxied (orange)** | Traffic flows through ArvanCloud's edge: caching, TLS termination, real-IP passthrough, origin shielding. The origin host is never exposed directly. |
| AiraCode landing/edge → `<YOUR_ORIGIN_HOST>` | **Proxied (orange)** | Same edge benefits for the developer surface. |
| Any host fronted by a *foreign* platform (e.g. a Vercel-hosted page) | **DNS-only (grey)** | The foreign platform must issue its own TLS (Let's Encrypt). Proxying would break that platform's cert challenge. Use a CNAME with `value.host_header = "source"`. |

**Rule of thumb:** proxy everything that points at your own origin; leave grey
anything that points at a third-party platform that manages its own TLS.

## Why CDN ↔ origin separation matters

The origin (`<YOUR_ORIGIN_HOST>`) should only ever be reached *through* the CDN.
Benefits:

- The origin IP isn't advertised in DNS, so it's harder to attack directly.
- The edge absorbs cacheable static traffic (the Next static exports), so the
  origin mostly handles dynamic API/WS traffic.
- The `default-deny.conf` nginx block returns **444** to any request whose Host
  isn't a known vhost — catching bare-IP scans and stray domains pointed at the
  origin (see the duplicate-content note below).

## Duplicate-content / domain-squat guard

If a third party points *their* domain at your origin IP, search engines may
index your content under their name. Two patterns handle it:

- **301 to canonical** — a dedicated `server { server_name theirdomain; return
  301 https://<YOUR_DOMAIN>$request_uri; }` block reassigns the ranking signal
  to your domain.
- **444 default** — `default-deny.conf` simply drops anything unrecognized.

Pick 301 if you know the offending domain and want the SEO juice back; 444 is
the catch-all for everything else.

## Purging the CDN cache

After a domestic deploy, purge so the new static export is served as one
consistent build (HTML + RSC `.txt` together):

```
POST https://napi.arvancloud.ir/cdn/4.0/domains/<YOUR_DOMAIN>/caching/purge
Authorization: Apikey <ARVAN_API_KEY>
Content-Type: application/json

{"purge":"all"}
```

`deploy/arvan-purge.example.sh` wraps this.

## Write-API quirks

1. **`302` to the napi root = the API-WAF rejected your request body.** Use a
   non-redirecting client (`curl` without `-L`, or `allow_redirects=False`) so
   you see the real error instead of a misleading 200 from the redirect target.
2. **CNAME `value.host_header` must be the literal string `"source"`.** A
   hostname there returns `422`.

API base: `https://napi.arvancloud.ir/cdn/4.0`. Auth header: `Apikey <key>`.
Store the write key only in a gitignored target (`deploy/targets/arvan-write-key`)
or the `ARVAN_API_KEY` env var — never in the repo.
