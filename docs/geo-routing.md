# Geo-block-aware routing

This is the single most important operational idea in Aira's infrastructure, and
the one most often gotten wrong. **Egress direction is not uniform.** Different
upstream services must be reached over different paths, because Iran's network
is asymmetric: some destinations are only reachable *from inside* the country,
and others are only reachable *from outside* it.

> Aira is built on persistent cognition (CognitiveX / CogX) — Aira knows you and
> never forgets. A memory that never forgets is only useful if the connection
> path to it is reliable. Getting egress routing right is what makes "always-on"
> actually always-on.

## The two classes of upstream

### 1. In-country endpoints → connect **DIRECT**

Examples: the **Rial/Toman payment gateway**, **FX-rate pollers** (crypto/fiat
exchanges used to price top-ups), and the OTP SMS provider.

These hosts are reachable **only from an Iranian IP**. If you route them through
a foreign egress proxy, the request arrives from a non-Iranian address and is
**geo-blocked** — it fails silently or times out. There is no workaround except
to connect directly from the in-country origin.

Implementation:
- Add these hostnames to `NO_PROXY` so the proxy is bypassed for them.
- In the application's HTTP clients, the in-country integrations construct their
  session with proxy-trust **disabled** (the Python equivalent is
  `trust_env=False`) so an ambient `HTTPS_PROXY` env var cannot accidentally
  reroute them through a foreign exit.

### 2. Foreign endpoints → optionally via `<EGRESS_PROXY_URL>`

Examples: some **foreign model gateways**, **web-search** providers, and
**speech-to-text** services.

These may be slow, throttled, or blocked when reached directly from an Iranian
IP. Routing them through an out-of-country proxy (`HTTPS_PROXY` /
`<EGRESS_PROXY_URL>`) restores reliable access.

Implementation:
- Set `HTTPS_PROXY` / `HTTP_PROXY` to your out-of-country proxy.
- Leave the in-country hosts in `NO_PROXY` (see above) so the split holds.

## The split in one picture

```
                         ┌─────────────────────────────────────┐
                         │           Origin (in Iran)          │
                         │                                     │
   payment gateway  ◄────┤ DIRECT (NO_PROXY, trust_env=False)  │
   FX pollers       ◄────┤   — these REQUIRE an Iranian IP     │
   OTP SMS          ◄────┤                                     │
                         │                                     │
   foreign models   ◄────┤ via <EGRESS_PROXY_URL> (HTTPS_PROXY)│────► out-of-country
   web search       ◄────┤   — direct is slow/blocked          │       proxy exit
   speech-to-text   ◄────┤                                     │
                         └─────────────────────────────────────┘
```

## Failure modes to recognize

| Symptom | Likely cause |
|---------|--------------|
| Payments silently fail / time out | Payment gateway being routed through a foreign proxy. Add it to `NO_PROXY`; disable proxy-trust on that client. |
| FX rates go stale (no updates) | FX poller proxied instead of direct. Same fix. |
| Foreign model calls hang or 403 | Foreign endpoint reached directly; set `HTTPS_PROXY`. |
| OTP codes never arrive | SMS provider proxied OR (separately) provider key missing. |

## Config surface

- `.env` / `aira-api.env`: `HTTPS_PROXY`, `HTTP_PROXY`, `NO_PROXY`.
- `deploy/targets/egress-proxy`: the out-of-country proxy used during remote
  dependency installs (pip/uv reaching PyPI/GitHub) — same direction principle.

Leaving the proxy vars **empty** means "everything direct," which is the correct
default for a purely in-country deployment with no foreign model routes.
