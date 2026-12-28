#!/usr/bin/env bash
# update_site.sh — pull the most recent released dashboard build and
# install it into a static web root.
#
# Deployment story:
#   1. Push to main and create/publish a GitHub release (optionally with a
#      version tag, e.g. v1.2.0).
#   2. The "Release Build" CI workflow builds the Therapy site (full
#      wasm-opt) and attaches dist.zip to that release.
#   3. On the server, run this script (e.g. via cron or a webhook) to pull
#      the newest release's dist.zip and swap it into the web root.
#
# Requirements: gh (GitHub CLI, authenticated), unzip.
#
# Usage:
#   scripts/update_site.sh [--repo owner/name] [--dest /var/www/dhw]
#
# Exit codes: 0 on success, non-zero on any failure. Safe to run repeatedly;
# the new build is only swapped in after the download+unzip fully succeeds.

set -euo pipefail

REPO="${REPO:-ConnectedSystems/dhw_to_sst_dashboard}"
DEST="${DEST:-/var/www/dhw-dashboard}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo) REPO="$2"; shift 2 ;;
        --dest) DEST="$2"; shift 2 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

echo "==> Repo:  $REPO"
echo "==> Dest:  $DEST"

# ── Find the most recent PUBLISHED release that has a dist.zip asset ─────
# `gh release list` returns most-recent-first. We skip the legacy
# "latest-build" rolling release if present, since versioned releases are
# the intended source for the public site.
echo "==> Looking for latest release with dist.zip..."
TAG=""
ASSET_URL=""
while IFS=$'\t' read -r r_tag r_title; do
    [[ "$r_tag" == "latest-build" ]] && continue
    url=$(gh release view "$r_tag" --repo "$REPO" --json assets \
        --jq '.assets[] | select(.name == "dist.zip") | .url' 2>/dev/null | head -n1)
    if [[ -n "$url" ]]; then
        TAG="$r_tag"
        break
    fi
done < <(gh release list --repo "$REPO" --limit 20 \
    --json tagName,title --jq '.[] | [.tagName, .title] | @tsv')

if [[ -z "$TAG" ]]; then
    echo "ERROR: no release with a dist.zip asset found in $REPO" >&2
    exit 1
fi
echo "==> Latest releasable build: $TAG"

# ── Download into a staging directory ────────────────────────────────────
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/dhw-dashboard.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

gh release download "$TAG" --repo "$REPO" --pattern 'dist.zip' --dir "$STAGE"
[[ -f "$STAGE/dist.zip" ]] || { echo "ERROR: dist.zip missing from release $TAG" >&2; exit 1; }

unzip -q -o "$STAGE/dist.zip" -d "$STAGE/site"
[[ -f "$STAGE/site/index.html" ]] || { echo "ERROR: dist.zip does not contain index.html" >&2; exit 1; }

# ── Atomic-ish swap: rsync into place (falls back to rm+cp) ──────────────
mkdir -p "$DEST"
if command -v rsync >/dev/null 2>&1; then
    # --delete keeps the web root in sync with the release contents.
    rsync -a --delete "$STAGE/site/" "$DEST/"
else
    rm -rf "${DEST:?}/"*
    cp -a "$STAGE/site/." "$DEST/"
fi

echo "==> Deployed $TAG to $DEST"
