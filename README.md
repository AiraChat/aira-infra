<div align="center">

# Aira Infra · زیرساخت لبهٔ آیرا

**Aira's reference Iran-edge infrastructure — templated, scrubbed, and public.**

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-7c6cf0?style=flat-square&labelColor=1a1a24)](https://www.apache.org/licenses/LICENSE-2.0)
[![npm @airachat](https://img.shields.io/badge/npm-%40airachat-7c6cf0?style=flat-square&labelColor=1a1a24&logo=npm&logoColor=white)](https://www.npmjs.com/org/airachat)
[![PyPI aira](https://img.shields.io/badge/PyPI-aira-7c6cf0?style=flat-square&labelColor=1a1a24&logo=pypi&logoColor=white)](https://pypi.org/project/aira/)
[![Site airachat.ir](https://img.shields.io/badge/site-airachat.ir-7c6cf0?style=flat-square&labelColor=1a1a24&logo=googlechrome&logoColor=white)](https://airachat.ir)
[![App](https://img.shields.io/badge/app-app.airachat.ir-7c6cf0?style=flat-square&labelColor=1a1a24)](https://app.airachat.ir)
[![Support](https://img.shields.io/badge/support-support%40airachat.ir-7c6cf0?style=flat-square&labelColor=1a1a24)](mailto:support@airachat.ir)

</div>

---

**Aira** is a Persian-first Cognitive AI. Where ordinary assistants forget you
the moment a chat ends, Aira is built on **CognitiveX (CogX)** — a
persistent-cognition engine that gives her real long-term memory. She gets to
know you, and she never forgets. *آیرا تو رو می‌شناسه؛ یادشم نمی‌ره.*

Engineered for how Iran actually connects: in-country edge infrastructure for
stable, low-latency access, native Rial/Toman payment, voice in and out
(STT/TTS), and a fully RTL, Persian-native experience. AiraChat is the
conversational product; AiraCode is the developer CLI for the same cognition.
One brand, two surfaces — both original, both built here.

<div dir="rtl">

**آیرا** یک هوش مصنوعی شناختیِ فارسی‌زبان است. برخلاف دستیارهای معمولی که با
بسته‌شدن هر گفتگو همه‌چیز را فراموش می‌کنند، آیرا روی موتور **CognitiveX (CogX)**
ساخته شده — موتور شناخت پیوسته که به او حافظهٔ بلندمدتِ واقعی می‌دهد. آیرا تو رو
می‌شناسه؛ یادشم نمی‌ره.

ساخته‌شده برای شرایط واقعی شبکهٔ ایران: زیرساخت لبه در داخل کشور برای دسترسی پایدار
و سریع، پرداخت ریالی/تومانی، صدا (تبدیل گفتار به متن و متن به گفتار) و تجربهٔ کاملاً
راست‌به‌چپ و بومیِ فارسی. آیراچت محصول گفتگومحور است و آیراکد ابزار خط‌فرمانِ
توسعه‌دهندگان روی همان شناخت. یک برند، دو سطح — هر دو اصیل، هر دو ساختهٔ همین‌جا.

</div>

---

## What this repo is

This is Aira's **reference Iran-edge infrastructure**, fully **templated and
scrubbed**. It documents *how* to run an Aira edge; it ships **no secrets and no
application code**.

Because Aira's whole promise is a memory that never forgets, the infrastructure's
job is to make access to that memory **fast and always-on under Iran's network
conditions** — in-country edge PoPs, in-region data co-location, and
geo-block-aware egress. This repo captures that design as deployable templates.

What's inside:
- `docker-compose.example.yml` / `docker-compose.prod.example.yml` — the data plane.
- `nginx/` — origin vhosts for landing/app/admin/pay/airacode + an unknown-host guard.
- `systemd/` — service units for the API and the AiraCode web/runner.
- `deploy/` — rsync-to-origin + ArvanCloud CDN-purge scripts.
- `docs/` — ArvanCloud DNS/CDN model, the geo-routing philosophy, and the TLS model.
- `ARCHITECTURE.md` — the full edge → origin → app/data design.

What's deliberately **not** inside: real origin hosts/IPs, any API key or secret,
TLS material, and the proprietary CognitiveX (CogX) engine source.

## Architecture at a glance

```
 Client (web / mobile / AiraCode CLI)
      │  HTTPS / WSS
      ▼
 ArvanCloud CDN  ── in-country edge PoPs, TLS termination, static cache,
      │              real-client-IP passthrough, origin shielding
      ▼
 Origin nginx (<YOUR_ORIGIN_HOST>)
      │   vhosts: landing · app · admin · pay · airacode
      │   rate-limit zones · default-deny(444) · /api/ + /ws/ proxy
      ▼
 API (FastAPI/uvicorn :8000) + chat WebSocket
      │
      ├─ Postgres + pgvector   → users, chats, CogX memory vectors
      ├─ Redis                 → sessions + rate-limit state
      ├─ MinIO                 → voice + attachments
      └─ payment/FX gateway    → Rial/Toman top-ups

 Egress split (see docs/geo-routing.md):
   • DIRECT  → in-country payment gateway, FX pollers, OTP SMS
   • PROXIED → some foreign model / search / STT providers, via <EGRESS_PROXY_URL>
```

Full detail in **[ARCHITECTURE.md](ARCHITECTURE.md)**.

## Deploy your own Aira edge

All steps use placeholders. Nothing here points at a real host or key.

1. **Clone & configure**
   ```bash
   git clone https://github.com/AiraChat/aira-infra.git
   cd aira-infra
   cp .env.example .env          # then fill in every <…> / changeme placeholder
   ```

2. **DNS + CDN** — point your domain at your origin via ArvanCloud.
   Make `@`, `app`, `admin`, `pay`, and the AiraCode host **proxied (orange)**
   records → `<YOUR_ORIGIN_HOST>`. See [`docs/arvan-cloud.md`](docs/arvan-cloud.md).

3. **TLS** — install your origin certificate at `/etc/nginx/ssl/origin.{crt,key}`
   (CDN-issued for proxied records, or certbot for grey ones).
   See [`docs/tls.md`](docs/tls.md). The `nginx/ssl/` path is gitignored.

4. **Datastores** — bring up Postgres (pgvector), Redis, and MinIO:
   ```bash
   make up                        # dev stack (docker-compose.example.yml)
   # or configure & run docker-compose.prod.example.yml for production
   ```

5. **nginx** — copy the templates to the host and reload:
   ```bash
   make nginx-test                # lints nginx/ in a throwaway container
   # then place nginx/nginx.conf, nginx/conf.d/*, nginx/snippets/* on the origin
   # and: nginx -t && systemctl reload nginx
   ```

6. **systemd** — install the service units + EnvironmentFile:
   ```bash
   cp systemd/aira-api.service /etc/systemd/system/
   cp systemd/aira-api.env.example /opt/aira/aira-api.env   # edit, chmod 600
   systemctl daemon-reload && systemctl enable --now aira-api
   ```
   (See [`systemd/README.md`](systemd/README.md) for the AiraCode units.)

7. **Deploy app artifacts + purge CDN** — fill `deploy/targets/*` (copy each
   `.example`), then:
   ```bash
   make deploy                    # rsync → origin, migrate, restart, purge CDN
   make cdn-purge                 # CDN purge on its own
   ```

## Configuration reference

Every key the stack reads, with dev defaults. Full list in
[`.env.example`](.env.example).

| Key | Purpose | Dev default |
|-----|---------|-------------|
| `ICB_APP_ENV` | Environment name | `production` |
| `LISTEN_PORT` | Host port nginx binds | `80` |
| `WEB_CONCURRENCY` | API worker count | `2` |
| `POSTGRES_PASSWORD` | Postgres superuser password | `changeme` |
| `ICB_DATABASE_URL` | Postgres DSN (pgvector DB) | `postgresql://…/aira` |
| `ICB_REDIS_URL` | Redis URL | `redis://redis:6379/0` |
| `ICB_MINIO_ENDPOINT` | MinIO endpoint | `minio:9000` |
| `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` | MinIO root creds | `minioadmin` / `changeme` |
| `ICB_JWT_SECRET` | Auth signing secret | generate one |
| `ICB_CORS_ORIGINS` | Allowed origins (JSON array) | app + landing |
| `ICB_OPENROUTER_API_KEY` / `ICB_OPENAI_API_KEY` / `ICB_ANTHROPIC_API_KEY` | Model routes | empty |
| `ICB_IMAGE_GENERATION_PROVIDER` | Image gen provider | `openrouter` |
| `ICB_KAVENEGAR_API_KEY` | OTP SMS provider | empty |
| `ICB_GATEWAY_URL` / `ICB_GATEWAY_SECRET` | Rial/Toman payment gateway | stub |
| `HTTPS_PROXY` / `HTTP_PROXY` / `NO_PROXY` | Geo-block-aware egress | empty / direct |
| `ICB_SENTRY_DSN` | Error reporting | empty |
| `ARVAN_API_KEY` | ArvanCloud CDN write key (purge) | placeholder UUID |
| `ORIGIN_SSH` | `user@host` of your origin | `user@your-origin-host` |
| `EGRESS_PROXY_URL` | Out-of-country proxy for remote installs | empty |
| `COGX_GIT_URL` | CognitiveX engine install source | empty (provided out-of-band) |

## Geo-block-aware routing

The most important operational idea here: **egress direction is not uniform.**
In-country services (payment, FX, OTP) must connect **direct** from the Iranian
origin or they get geo-blocked; some foreign services need an out-of-country
proxy. Read **[`docs/geo-routing.md`](docs/geo-routing.md)** before going live.

## Security & secret hygiene

**This repo is public and scrubbed.** Treat it that way:

- **Never commit** a filled-in `.env`, an `aira-api.env`, TLS certs/keys, an ADC
  JSON, a real `deploy/targets/*` file, or a CDN write key. `.gitignore` enforces
  all of these — keep only the `.example` siblings tracked.
- All shipped values are placeholders (`<YOUR_ORIGIN_HOST>`, `<YOUR_DOMAIN>`,
  `<ARVAN_API_KEY>`, `changeme`, `00000000-…`). Replace them locally, not in git.
- The proprietary **CognitiveX (CogX)** engine source is intentionally absent;
  it's provided to operators out-of-band as `<COGX_GIT_URL>`.

## Links

- Site — <https://airachat.ir>
- App — <https://app.airachat.ir>
- AiraCode CLI — <https://airachat.ir/airacode>
- Org — <https://github.com/AiraChat> · "Persian Cognitive AI"
- Support — <support@airachat.ir>

## License

[Apache-2.0](LICENSE) © 2026 AiraChat / Aira Inc. See [`NOTICE`](NOTICE).
