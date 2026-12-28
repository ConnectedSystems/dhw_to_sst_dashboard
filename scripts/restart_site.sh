#!/usr/bin/env bash
# restart_site.sh — apply config changes and restart the web server
# serving the static DHW dashboard.
#
# New architecture (post Therapy migration): the dashboard is a static
# site in /var/www/dhw-dashboard, deployed by scripts/update_site.sh from
# GitHub Releases. There is no long-running Julia process anymore (the
# old dhw-dashboard.service running bin/cloud_launch.jl is obsolete).
#
# This script:
#   1. reloads systemd config (in case unit files changed)
#   2. optionally pulls the latest release (UPDATE_SITE=1)
#   3. restarts the web server (nginx by default; override with WEB_SERVER)
#   4. reports status
#
# Usage:
#   ./restart_site.sh              # restart web server only
#   UPDATE_SITE=1 ./restart_site.sh   # also pull the latest release first

set -euo pipefail

WEB_SERVER="${WEB_SERVER:-nginx}"
DEST="${DEST:-/var/www/dhw-dashboard}"

# 1. Reload systemd unit files (no-op if nothing changed, but harmless).
systemctl daemon-reload

# 2. Optionally deploy the latest release before restarting.
if [[ "${UPDATE_SITE:-0}" == "1" ]]; then
    echo "==> Pulling latest release..."
    "$(dirname "$0")/update_site.sh"
fi

# 3. Restart the web server.
echo "==> Restarting $WEB_SERVER..."
systemctl restart "$WEB_SERVER"

# 4. Verify.
echo "==> Status:"
systemctl status "$WEB_SERVER" --no-pager -l || true

# Sanity check: the site files exist where the web server expects them.
if [[ -f "$DEST/index.html" ]]; then
    echo "==> Site files present in $DEST"
else
    echo "WARNING: $DEST/index.html missing — run update_site.sh first" >&2
fi
