#!/usr/bin/env bash
# Mirror the Pi's /srv/library to the Mac copy served by compose/. Resumable; rerun to update.
# Usage: scripts/sync-from-pi.sh [dest]   (dest defaults to $LIBRARY_DIR or build/library)
set -euo pipefail
. "$(dirname "$0")/common.sh"

dest=${1:-${LIBRARY_DIR:-$root/build/library}}
mkdir -p "$dest"
pi_rsync -rlt --delete --partial --stats \
  --exclude '*.bak-*' --exclude '*.part' --exclude 'zim-manifest*.tsv' \
  "$pi:/srv/library/" "$dest/"
