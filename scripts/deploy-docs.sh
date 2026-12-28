#!/usr/bin/env bash
# Build a doc collection's index and sync it to the Pi.
# Usage: scripts/deploy-docs.sh <topic> ["<page title>"]   (title defaults to the TSV's #title line; PDFs staged in build/docs-staging/<topic>/)
set -euo pipefail
. "$(dirname "$0")/common.sh"

topic=${1:?topic}
title=${2:-}
stage="$root/build/docs-staging/$topic"
extra="$root/content/$topic-docs-extra.html"
args=("$root/content/$topic-docs.tsv" "$title" "$stage/index.html")
[ -f "$extra" ] && args+=("$extra")
python3 -I "$root/scripts/make-docs-index.py" "${args[@]}"
pi_rsync -a "$stage/" "$pi:/srv/library/docs/$topic/"
pi_ssh "sudo chmod -R a+rX /srv/library/docs/$topic && du -sh /srv/library/docs/$topic && df -h /srv | tail -1"
pi_ssh 'if [ -f /usr/local/lib/localpi/index-docs.py ]; then sudo python3 -I /usr/local/lib/localpi/index-docs.py | tail -1; fi'
