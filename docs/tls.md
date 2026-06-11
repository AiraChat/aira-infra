# TLS — origin certificate model

The nginx vhosts all reference one cert pair:

```
ssl_certificate     /etc/nginx/ssl/origin.crt;
ssl_certificate_key /etc/nginx/ssl/origin.key;
```

`nginx/ssl/` is **gitignored** — cert material must never enter this repo. Mount
or copy your own cert into that path on the origin.

## Two ways to provision the cert

### 1. CDN-issued origin certificate (recommended for proxied records)

When a record is **proxied (orange)** through ArvanCloud, the visitor's TLS is
terminated at the CDN edge. The connection from the edge to your origin uses an
**origin certificate** — issued by the CDN, valid only for the CDN↔origin hop.
Download it from the ArvanCloud dashboard and install it as
`/etc/nginx/ssl/origin.{crt,key}`.

Because the edge is the public-facing TLS endpoint, this origin cert never has
to be a publicly-trusted leaf — it only needs to satisfy the CDN's origin-pull.

### 2. Self-managed via certbot (for DNS-only / grey records)

If a hostname is **DNS-only (grey)** — pointing straight at your origin without
the CDN in front — you need a publicly-trusted certificate. Use certbot:

```bash
certbot --nginx -d <YOUR_DOMAIN> -d www.<YOUR_DOMAIN>
# AiraCode surface:
certbot --nginx -d airacode.ir -d www.airacode.ir
```

Then point the `ssl_certificate*` directives at the issued
`/etc/letsencrypt/live/<domain>/fullchain.pem` and `privkey.pem`, or symlink
them into `/etc/nginx/ssl/`.

## Permissions

```bash
install -d -m 700 /etc/nginx/ssl
install -m 600 origin.key /etc/nginx/ssl/origin.key
install -m 644 origin.crt /etc/nginx/ssl/origin.crt
```

## What's intentionally NOT here

No certificates, keys, CSRs, or fingerprints. This repo is public and scrubbed;
all cert material lives only on the origin and in `.gitignore`d paths.
