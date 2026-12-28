#!/usr/bin/env bash
# Install the Library hotspot and wifi-mode on the Pi without switching modes; then run `wifi-mode ap` there.
# Usage: scripts/setup-hotspot.sh   (HOTSPOT_PASS in .env sets the hotspot password on first install)
set -euo pipefail
. "$(dirname "$0")/common.sh"
stage=/tmp/localpi-network

pi_ssh "rm -rf $stage && mkdir -m 700 $stage"
pi_scp "$root"/pi/network/* "$pi:$stage/"
if [ -n "${HOTSPOT_PASS:-}" ]; then
  printf '%s' "$HOTSPOT_PASS" | pi_ssh "umask 077; cat > $stage/passphrase"
fi

pi_ssh sudo bash -s -- "$stage" <<'EOF'
set -euo pipefail
stage=$1
backup=/etc/localpi/backup-$(date +%Y%m%d-%H%M%S)
install -d -m 755 /etc/localpi
install -d -m 700 /etc/localpi/wifi "$backup"
cp -a /etc/netplan /etc/hosts /etc/hostname "$backup/"

DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends hostapd dnsmasq iw >/dev/null
install -m 755 "$stage/wifi-mode" /usr/local/sbin/wifi-mode
install -m 644 "$stage/wlan0-ap.network" /etc/localpi/wlan0-ap.network
install -m 644 "$stage/dnsmasq-library.conf" /etc/dnsmasq.d/library.conf
install -m 644 "$stage/wifi-fallback.service" /etc/systemd/system/wifi-fallback.service
install -m 644 "$stage/cloud-localpi.cfg" /etc/cloud/cloud.cfg.d/99-localpi.cfg
[ -f /etc/netplan/60-eth0.yaml ] || install -m 600 "$stage/60-eth0.yaml" /etc/netplan/60-eth0.yaml
systemctl daemon-reload

if [ ! -s /etc/hostapd/hostapd.conf ]; then
  [ -s "$stage/passphrase" ] || { echo "first install needs HOTSPOT_PASS" >&2; exit 1; }
  pass=$(cat "$stage/passphrase")
  umask 077
  { grep -v '^wpa_passphrase=' "$stage/hostapd.conf.template"; printf 'wpa_passphrase=%s\n' "$pass"; } > /etc/hostapd/hostapd.conf
  umask 022
fi
chmod 600 /etc/hostapd/hostapd.conf

# Keep the home Wi-Fi as a saved profile; same netplan content, so nothing changes yet.
if [ -f /etc/netplan/50-cloud-init.yaml ] && [ ! -f /etc/localpi/wifi/home.yaml ]; then
  install -m 600 /etc/netplan/50-cloud-init.yaml /etc/localpi/wifi/home.yaml
  mv /etc/netplan/50-cloud-init.yaml /etc/netplan/60-wifi-client.yaml
  chmod 600 /etc/netplan/60-wifi-client.yaml
  echo client > /etc/localpi/wifi-mode
  echo home > /etc/localpi/wifi-profile
fi
netplan generate

if [ "$(hostname)" != library ]; then
  old=$(hostname)
  hostnamectl set-hostname library
  sed -i "s/\b$old\b/library/g" /etc/hosts
  grep -q '\blibrary\b' /etc/hosts || echo '127.0.1.1 library' >> /etc/hosts
  systemctl restart avahi-daemon
fi

rm -rf "$stage"
echo "installed; backup in $backup; mode: $(cat /etc/localpi/wifi-mode 2>/dev/null || echo unset)"
EOF
