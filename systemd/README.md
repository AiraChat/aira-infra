# systemd — Aira service units (templated)

Generic unit files for running Aira on a bare host (no docker). They assume the
app is deployed at `/opt/aira` and run as a `aira` user. Rename/repath to taste.

| Unit | What it runs |
|------|--------------|
| `aira-api.service` | The FastAPI/uvicorn API (port 8000). Reads `aira-api.env`. |
| `aira-api.env.example` | EnvironmentFile template (keys only, dummy values). |
| `airacode-web.service` | AiraCode-on-the-Web Next.js app (port 3030). |
| `airacode-runner.service` | The AiraCode session runner (Python module). |

## Install

```bash
# Create the service user and app dir (one-time)
useradd --system --home /opt/aira --shell /usr/sbin/nologin aira

# API
cp systemd/aira-api.service     /etc/systemd/system/aira-api.service
cp systemd/aira-api.env.example /opt/aira/aira-api.env     # then EDIT, chmod 600
chmod 600 /opt/aira/aira-api.env
chown aira:aira /opt/aira/aira-api.env

# AiraCode services (optional)
cp systemd/airacode-web.service    /etc/systemd/system/
cp systemd/airacode-runner.service /etc/systemd/system/

systemctl daemon-reload
systemctl enable --now aira-api airacode-web airacode-runner
```

## EnvironmentFile note

`aira-api.service` and `airacode-runner.service` both read
`/opt/aira/aira-api.env`. That file is the bare-host equivalent of the root
`.env` — it holds secrets, so keep it `chmod 600`, owned by `aira`, and OUT of
git. The `.example` here is the only version that should ever be committed.

## Logs

```bash
journalctl -u aira-api -f
journalctl -u airacode-runner -f
```
