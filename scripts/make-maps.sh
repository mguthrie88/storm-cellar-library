#!/usr/bin/env bash
# Cut the offline map on the Pi from the latest Protomaps planet build (reads only the needed byte ranges).
# Usage: scripts/make-maps.sh   (MAP_BBOX, MAP_MAXZOOM in .env; MAP_SOURCE to pin a build URL)
set -euo pipefail
. "$(dirname "$0")/common.sh"

bbox=${MAP_BBOX:?set MAP_BBOX=min_lon,min_lat,max_lon,max_lat in .env}
maxzoom=${MAP_MAXZOOM:-15}
if [ -z "${MAP_SOURCE:-}" ]; then
  key=$(curl -fsS https://build-metadata.protomaps.dev/builds.json | grep -o '"key":"[0-9]*\.pmtiles"' | tail -1 | cut -d'"' -f4)
  MAP_SOURCE=https://build.protomaps.com/$key
fi
echo "source $MAP_SOURCE bbox $bbox maxzoom $maxzoom"

pi_ssh sudo bash -s -- "$MAP_SOURCE" "$bbox" "$maxzoom" <<'EOF'
set -euo pipefail
src=$1; bbox=$2; maxzoom=$3
out=/srv/library/www/maps/southeast.pmtiles
tmp=/srv/library/www/maps/.southeast.new.pmtiles
pmtiles extract "$src" "$tmp" --bbox="$bbox" --maxzoom="$maxzoom" --dry-run 2>&1 | tail -3
pmtiles extract "$src" "$tmp" --bbox="$bbox" --maxzoom="$maxzoom"
mv "$tmp" "$out"
chmod 644 "$out"
ls -lh "$out"
EOF
