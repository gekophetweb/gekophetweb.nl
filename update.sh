#!/usr/bin/env bash
# Nightly update: pull the latest code, rebuild the website image on a fresh
# nginx base image, pull the newest cloudflared and restart what changed.
# Safe to run by hand. Schedule it with cron (see README, "Automatic nightly updates").
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

# Never run two updates at the same time.
lockdir="${TMPDIR:-/tmp}/gekophetweb-update.lock"
if ! mkdir "$lockdir" 2>/dev/null; then
  log "Another update is already running, skipping (remove $lockdir if that is not true)."
  exit 0
fi
trap 'rmdir "$lockdir"' EXIT

log "Update started"

branch="$(git rev-parse --abbrev-ref HEAD)"
if [ "$branch" = "HEAD" ]; then
  log "Checked out at a fixed tag/commit, not pulling code."
else
  git fetch --quiet origin "$branch"
  if [ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$branch")" ]; then
    git pull --ff-only --quiet origin "$branch"
    log "Code updated to $(git rev-parse --short HEAD)"
  else
    log "Code already up to date ($(git rev-parse --short HEAD))"
  fi
fi

# --pull refreshes the nginx base image so security patches are picked up.
docker compose build --pull --quiet
# cloudflared has pull_policy: always, so this also pulls its latest release.
docker compose up -d --remove-orphans

docker image prune -f >/dev/null

log "Update finished"
docker compose ps
