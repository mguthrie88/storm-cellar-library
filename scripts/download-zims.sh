#!/usr/bin/env bash
# Start downloading the ZIMs in a manifest onto the Pi, in the background; rerun to resume.
# Usage: scripts/download-zims.sh [manifest]   (default content/zim-manifest.tsv; watch with: ssh <pi> journalctl -fu library-download)
set -euo pipefail
. "$(dirname "$0")/common.sh"

manifest=${1:-$root/content/zim-manifest.tsv}
pi_rsync -t "$manifest" "$pi:/srv/library/zim-manifest.tsv"
pi_ssh 'sudo systemctl reset-failed library-download 2>/dev/null; sudo systemd-run --unit=library-download /usr/local/bin/download-manifest.sh /srv/library/zim-manifest.tsv'
