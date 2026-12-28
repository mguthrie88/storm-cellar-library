#!/usr/bin/env bash
# Install kiwix-serve.service and the welcome-page generator on the Pi, rebuild the welcome page, restart Kiwix.
# Usage: scripts/deploy-kiwix.sh
set -euo pipefail
. "$(dirname "$0")/common.sh"
stage=/tmp/localpi-kiwix

pi_ssh "rm -rf $stage && mkdir -m 700 $stage"
pi_scp "$root/scripts/make-kiwix-index.py" "$root/pi/kiwix-serve.service" "$root/pi/download-manifest.sh" "$pi:$stage/"

pi_ssh sudo bash -s -- "$stage" <<'EOF'
set -euo pipefail
stage=$1
install -d -m 755 /usr/local/lib/localpi /srv/library/generated
install -m 644 "$stage/make-kiwix-index.py" /usr/local/lib/localpi/make-kiwix-index.py
install -m 755 "$stage/download-manifest.sh" /usr/local/bin/download-manifest.sh
[ -f /srv/library/library.xml ] || printf '<library version="20110515">\n</library>\n' > /srv/library/library.xml
python3 -I /usr/local/lib/localpi/make-kiwix-index.py /srv/library/library.xml /srv/library/generated/kiwix-index.html
chmod 644 /srv/library/generated/kiwix-index.html
install -m 644 "$stage/kiwix-serve.service" /etc/systemd/system/kiwix-serve.service
systemctl daemon-reload
systemctl restart kiwix-serve
rm -rf "$stage"
sleep 2
echo "kiwix-serve: $(systemctl is-active kiwix-serve)"
EOF
