# gekophetweb.nl

Static website for **Gek op het Web**, served by nginx in Docker and published to the internet through a **Cloudflare Tunnel** (no open ports on the host).

## Structure

```
site/               Static website (index, privacy, terms, 404, assets)
nginx.conf          nginx config: clean URLs, security headers, /healthz
Dockerfile          nginx-unprivileged image with the site baked in
docker-compose.yml  web + cloudflared (cloudflared tracks :latest, not version-locked)
update.sh           Nightly update script for Linux / macOS (cron)
update.ps1          Nightly update script for Windows (Task Scheduler)
.env.example        Template for the tunnel token
```

## Install guide

### 1. Prerequisites

- A server or PC with **Docker** and **Docker Compose v2** installed
  - Linux: [Docker Engine](https://docs.docker.com/engine/install/) (includes the `docker compose` plugin)
  - Windows / macOS: [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- **Git**
- A **Cloudflare account** with the `gekophetweb.nl` domain added and its nameservers pointing to Cloudflare
- Outbound internet access from the server. No inbound ports or port forwarding are needed.

Check that Docker works:

```bash
docker --version
docker compose version
```

### 2. Get the code

```bash
git clone https://github.com/gekophetweb/gekophetweb.nl.git
cd gekophetweb.nl
git checkout main
```

To install a specific release, check out its tag instead, for example `git checkout v1.0.0`.

### 3. Create the Cloudflare Tunnel

1. Log in to the [Cloudflare dashboard](https://dash.cloudflare.com/) and open **Zero Trust**.
2. Go to **Networks → Tunnels** and click **Create a tunnel**.
3. Choose **Cloudflared** as the connector type and give the tunnel a name, such as `gekophetweb`.
4. On the install screen, choose **Docker**. Copy only the token: the long string after `--token` in the command shown. You do not need to run that command.
5. Go to the **Public Hostname** step and add:

   | Subdomain | Domain | Type | URL |
   |---|---|---|---|
   | *(empty)* | `gekophetweb.nl` | HTTP | `web:8080` |
   | `www` | `gekophetweb.nl` | HTTP | `web:8080` |

   `web` is the name of the website container in `docker-compose.yml`. cloudflared reaches it over the shared Docker network.
6. Save the tunnel. Cloudflare creates the DNS records for these hostnames automatically.

### 4. Configure the token

Create a `.env` file from the template:

```bash
# Linux / macOS
cp .env.example .env
```

```powershell
# Windows (PowerShell)
Copy-Item .env.example .env
```

Open `.env` and replace the placeholder with your token:

```
TUNNEL_TOKEN=eyJhIjoi...
```

`.env` is in `.gitignore`. Never commit it: anyone with the token can run your tunnel.

### 5. Start the website and tunnel

```bash
docker compose up -d --build
```

This builds the website image, waits until it reports healthy, and then starts the tunnel.

### 6. Check that it works

```bash
docker compose ps
```

Both `gekophetweb-web` and `gekophetweb-tunnel` should be `Up`, and the web container should be `(healthy)`.

- Local: open http://localhost:8080 (or the port you set as `WEB_PORT` in `.env`). The site is only reachable from the server itself on this port.
- Tunnel: `docker compose logs cloudflared` should show `Registered tunnel connection`. In Cloudflare, the tunnel status should be **Healthy**.
- Public: open https://gekophetweb.nl.

## Updating

Pull the latest code and rebuild:

```bash
git pull
docker compose up -d --build
```

The `cloudflared` image is intentionally unpinned (`:latest` with `pull_policy: always`), so every `docker compose up -d` also pulls the newest cloudflared release.

### Automatic nightly updates

`update.sh` (Linux / macOS) and `update.ps1` (Windows) do a full update in one go:

1. `git pull --ff-only` on the checked-out branch (skipped when a release tag is checked out)
2. Rebuild the website image with `--pull`, so security fixes in the nginx base image are picked up
3. `docker compose up -d`, which also pulls the newest cloudflared and restarts only the containers that changed
4. Remove old, unused images

You can also run the scripts by hand. If an update is already running, a new run skips itself. Run one manually first and check the output before you schedule it.

#### Linux / macOS (cron)

Make the script executable and test it:

```bash
chmod +x update.sh
./update.sh
```

The user that runs it needs access to Docker (root, or a member of the `docker` group) and to the git checkout. Open that user's crontab:

```bash
crontab -e
```

Add this line to run the update every night at 04:00. Replace `/opt/gekophetweb.nl` with the full path to your checkout:

```
0 4 * * * /opt/gekophetweb.nl/update.sh >> /opt/gekophetweb.nl/update.log 2>&1
```

Check that it is scheduled with `crontab -l`. After the first night, read `update.log` to confirm it ran.

#### Windows (Task Scheduler)

Test the script first, from the project folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\update.ps1
```

Then register a daily task at 04:00. Run this in PowerShell from the project folder:

```powershell
$dir = (Get-Location).Path
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -Command `"& '$dir\update.ps1' *>> '$dir\update.log'`""
$trigger = New-ScheduledTaskTrigger -Daily -At 4am
Register-ScheduledTask -TaskName 'gekophetweb nightly update' -Action $action -Trigger $trigger -Description 'Pull and rebuild gekophetweb.nl'
```

Docker Desktop runs per user, so the task only runs while you are signed in to Windows. To test it right away, run `Start-ScheduledTask 'gekophetweb nightly update'` and then read `update.log`. To remove it, run `Unregister-ScheduledTask 'gekophetweb nightly update'`.

`update.log` is in `.gitignore`. It grows over time, so delete it now and then.

## Common commands

| Task | Command |
|---|---|
| Run only the website locally (no tunnel) | `docker compose up -d --build web` |
| View logs | `docker compose logs -f` |
| Restart | `docker compose restart` |
| Stop and remove containers | `docker compose down` |

## Troubleshooting

- **The tunnel container keeps restarting.** `TUNNEL_TOKEN` is missing or wrong. Check `.env`, then run `docker compose up -d` again.
- **Cloudflare shows error 502 or "Bad gateway".** The public hostname's service URL must be `http://web:8080`, not `localhost`. Check that the web container is healthy with `docker compose ps`.
- **Port 8080 is already in use.** Set another port in `.env`, for example `WEB_PORT=8081`, then run `docker compose up -d` again. The tunnel does not use this port.
- **Changes to the site don't appear.** The site is baked into the image, so rebuild with `docker compose up -d --build`. Cloudflare may also cache pages; purge the cache in the dashboard if needed.

## Project subdomains

`vaults`, `library`, `bugreport` and `musicrelease` are separate apps. To publish one through the same tunnel, add a public hostname for it (for example `vaults.gekophetweb.nl`) pointing at that app's container, and make sure the container is on the same Docker network as `cloudflared`.
