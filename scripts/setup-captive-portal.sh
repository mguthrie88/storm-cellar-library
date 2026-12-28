#!/usr/bin/env bash
# Install the hotspot captive portal (helper service + dnsmasq probe hosts), then deploy www/ and the Caddyfile.
# Usage: scripts/setup-captive-portal.sh
set -euo pipefail
. "$(dirname "$0")/common.sh"
stage=/tmp/localpi-captive

pi_ssh "rm -rf $stage && mkdir -m 700 $stage"
pi_scp "$root"/pi/captive/* "$pi:$stage/"

pi_ssh sudo bash -s -- "$stage" <<'EOF'
set -euo pipefail
stage=$1
install -d -m 755 /usr/local/lib/localpi
install -m 644 "$stage/captive-portal.py" /usr/local/lib/localpi/captive-portal.py
install -m 644 "$stage/captive-portal.service" /etc/systemd/system/captive-portal.service
systemctl daemon-reload
systemctl enable --now captive-portal.service >/dev/null 2>&1
systemctl restart captive-portal.service
dnsmasq --test -C "$stage/dnsmasq-captive.conf" >/dev/null
install -m 644 "$stage/dnsmasq-captive.conf" /etc/dnsmasq.d/captive.conf
if systemctl is-active -q dnsmasq; then systemctl restart dnsmasq; fi
rm -rf "$stage"
echo "captive-portal: $(systemctl is-active captive-portal) dnsmasq: $(systemctl is-active dnsmasq)"
EOF

"$root/scripts/deploy-www.sh"
