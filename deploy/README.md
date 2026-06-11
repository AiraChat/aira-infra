# deploy — origin sync + CDN purge (templated)

The Aira deploy model is intentionally simple: **build locally, rsync to the
origin over SSH, restart services, purge the CDN.** No CI runner sits inside
Iran; the origin only needs SSH reachability.

| File | Role |
|------|------|
| `deploy.example.sh` | rsync API + built SPAs → origin, install deps, migrate, restart, purge CDN. |
| `arvan-purge.example.sh` | Standalone ArvanCloud CDN cache purge. |
| `targets/*.example` | Placeholder target files. Copy each to its non-`.example` name (gitignored) and fill in. |

## Targets

| Real file (gitignored) | Holds | Env override |
|------------------------|-------|--------------|
| `targets/origin-ssh` | `user@host` of your origin | `ORIGIN_SSH` |
| `targets/egress-proxy` | out-of-country proxy URL for remote pip/uv | `EGRESS_PROXY_URL` |
| `targets/arvan-write-key` | ArvanCloud CDN write key | `ARVAN_API_KEY` |

Env vars take priority over the files. Never commit a filled-in target.

## ArvanCloud write-API quirks (read before scripting against it)

1. **A `302` to the napi root means the API-WAF rejected your request body.**
   Do *not* follow the redirect (`curl` without `-L`, or `allow_redirects=False`
   in Python) — otherwise you get a misleading 200 from the redirect target and
   never see the real error. `arvan-purge.example.sh` checks for this.
2. **CNAME records:** `value.host_header` must be the literal string `"source"`.
   Passing a hostname there returns `422`. (Relevant when scripting DNS, not
   purge — documented here so it lives next to the other quirk.)

See `../docs/arvan-cloud.md` for the full DNS/CDN model.

## CognitiveX (CogX) engine

`deploy.example.sh` installs Aira's persistent-cognition engine from a source
you pass as `COGX_GIT_URL`. CogX is **proprietary** — its source is provided to
operators out-of-band and is intentionally absent from this public repo. The
deploy step also notes (without shipping) the embedding-dimension alignment that
keeps CogX's vector width in lockstep with the `vector(N)` memories column.
