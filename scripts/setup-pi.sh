#!/usr/bin/env bash
# Prepare a fresh Pi (Ubuntu, arm64): packages, pmtiles, /srv/library, Kiwix and Caddy with the start page. Safe to rerun.
# Usage: scripts/setup-pi.sh   (then: setup-hotspot.sh, setup-captive-portal.sh, download-zims.sh, make-maps.sh, deploy-docs.sh)
set -euo pipefail
. "$(dirname "$0")/common.sh"

PMTILES_VERSION=${PMTILES_VERSION:-1.31.2}

pi_ssh sudo bash -s -- "$PMTILES_VERSION" <<'EOF'
set -euo pipefail
ver=$1
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null
apt-get install -y -q --no-install-recommends caddy kiwix-tools python3 rsync curl ca-certificates >/dev/null

if ! pmtiles version 2>/dev/null | grep -q "$ver"; then
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/pmtiles.tgz" "https://github.com/protomaps/go-pmtiles/releases/download/v$ver/go-pmtiles_${ver}_Linux_arm64.tar.gz"
  tar -xzf "$tmp/pmtiles.tgz" -C "$tmp" pmtiles
  install -m 755 "$tmp/pmtiles" /usr/local/bin/pmtiles
  rm -rf "$tmp"
fi

install -d -m 755 /srv/library /srv/library/zim /srv/library/docs /srv/library/generated /srv/library/www /srv/library/www/maps
[ -f /etc/caddy/Caddyfile.orig ] || cp -a /etc/caddy/Caddyfile /etc/caddy/Caddyfile.orig 2>/dev/null || true
systemctl enable -q caddy
echo "packages ok; pmtiles $(pmtiles version 2>&1 | head -1)"
EOF

"$root/scripts/deploy-kiwix.sh"
"$root/scripts/deploy-www.sh"
