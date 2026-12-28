#!/usr/bin/env bash
# Install the library search API, build the PDF text index, then deploy www/ and the Caddyfile. Run scripts/setup-ollama.sh first for AI search.
# Usage: scripts/setup-search.sh   (model from SEARCH_MODEL in .env, default qwen3:1.7b)
set -euo pipefail
. "$(dirname "$0")/common.sh"
stage=/tmp/localpi-search
model=${SEARCH_MODEL:-qwen3:1.7b}

pi_ssh "rm -rf $stage && mkdir -m 700 $stage"
pi_scp "$root"/pi/search/* "$pi:$stage/"

pi_ssh sudo bash -s -- "$stage" "$model" <<'EOF'
set -euo pipefail
stage=$1 model=$2
command -v pdftotext >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends poppler-utils >/dev/null
install -d -m 755 /usr/local/lib/localpi
install -m 644 "$stage/library-search.py" "$stage/index-docs.py" /usr/local/lib/localpi/
install -m 644 "$stage/library-search.service" /etc/systemd/system/library-search.service
echo "SEARCH_MODEL=$model" > /etc/default/library-search
rm -rf "$stage"
python3 -I /usr/local/lib/localpi/index-docs.py | tail -1
systemctl daemon-reload
systemctl enable -q library-search
systemctl restart library-search
echo "library-search: $(systemctl is-active library-search), model $model"
EOF

"$root/scripts/deploy-www.sh"
