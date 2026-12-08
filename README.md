# Pulse (Strava rebuild)

This repository has been rebuilt from scratch as a minimal Strava app.

- Frontend: Vite + React on `127.0.0.1:43817`
- Strava backend bridge: local worker on `127.0.0.1:8790`
- Public host: `https://fitlogic.jamestd.co.uk`

## 1) Fresh local setup

```bash
npm install
cp .env.example .env
cp worker/.dev.vars.example worker/.dev.vars
```

Set values:

- `.env`
  - `VITE_STRAVA_API_URL=https://fitlogic.jamestd.co.uk`
- `worker/.dev.vars`
  - `STRAVA_CLIENT_ID=<your strava app id>`
  - `STRAVA_CLIENT_SECRET=<your strava secret>`
  - `APP_URL=https://fitlogic.jamestd.co.uk`
  - `STRAVA_REDIRECT_URI=https://fitlogic.jamestd.co.uk/api/strava/callback`

## 2) Start both services

Terminal A (frontend on same port as before):

```bash
npm run preview -- --host 127.0.0.1 --port 43817 --strictPort
```

Terminal B (Strava bridge):

```bash
npm run worker:dev
```

### Windows always-on

From PowerShell in the project folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install-autostart.ps1
```

This installs two scheduled tasks:

- `PulseTrainingPlanner` (web app on `43817`)
- `PulseStravaWorker` (Strava API worker on `8790`)

Remove later:

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall-autostart.ps1
```

## 3) Cloudflare Tunnel routes

Use two published routes in the same tunnel:

1. `fitlogic.jamestd.co.uk` -> `http://127.0.0.1:43817`
2. `fitlogic.jamestd.co.uk/api/strava/*` -> `http://127.0.0.1:8790`

Important: use `127.0.0.1`, not `localhost`, on Windows.

## 4) Strava app settings

In Strava API settings:

- Authorization callback domain: `fitlogic.jamestd.co.uk`
- Redirect URI: `https://fitlogic.jamestd.co.uk/api/strava/callback`

## 5) Quick checks

Frontend:

```bash
curl http://127.0.0.1:43817/
```

Worker:

```bash
curl http://127.0.0.1:8790/api/strava/status
```

The worker should return JSON (`connected: false` before linking Strava).
