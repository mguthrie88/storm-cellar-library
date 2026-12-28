#!/usr/bin/env bash
# Sync www/ and the Caddyfile to the Pi and write the map's config.js; map data (*.pmtiles) on the Pi is left alone.
# Usage: scripts/deploy-www.sh
set -euo pipefail
. "$(dirname "$0")/common.sh"

num='-?[0-9]+(\.[0-9]+)?'
places=
IFS=';' read -r -a entries <<< "${MAP_PLACES:-}"
for e in ${entries[@]+"${entries[@]}"}; do
  [ -n "$e" ] || continue
  name=${e%%:*} at=${e#*:}
  [[ $e == *:* && -n $name && $at =~ ^$num,$num,$num$ ]] || { echo "bad MAP_PLACES entry (want Name:lon,lat,zoom): $e" >&2; exit 1; }
  name=${name//\\/\\\\}; name=${name//\"/\\\"}
  places+="${places:+,}{\"name\":\"$name\",\"go\":[$at]}"
done
start=null
if [ -n "${MAP_START:-}" ]; then
  [[ $MAP_START =~ ^$num,$num,$num$ ]] || { echo "bad MAP_START (want lon,lat,zoom): $MAP_START" >&2; exit 1; }
  start="[$MAP_START]"
fi

pi_rsync -rlt --delete --exclude '*.pmtiles' --exclude '/maps/config.js' "$root/www/" "$pi:/srv/library/www/"
printf 'window.MAP_CONFIG = {"places":[%s],"start":%s};\n' "$places" "$start" | pi_ssh 'sudo tee /srv/library/www/maps/config.js >/dev/null'
pi_rsync -t "$root/pi/Caddyfile" "$pi:/etc/caddy/Caddyfile"
pi_ssh 'sudo caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1 && sudo systemctl reload caddy && echo "caddy: $(systemctl is-active caddy)"'
