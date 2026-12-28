#!/usr/bin/env bash
# Install Ollama (CPU build, listening on localhost only) on the Pi and pull the given models. Safe to rerun.
# Usage: scripts/setup-ollama.sh [model ...]   e.g. scripts/setup-ollama.sh llama3.2:3b
set -euo pipefail
. "$(dirname "$0")/common.sh"

OLLAMA_VERSION=${OLLAMA_VERSION:-0.40.26}

pi_scp "$root/pi/ollama.service" "$pi:/tmp/ollama.service"
pi_ssh sudo bash -s -- "$OLLAMA_VERSION" "$@" <<'EOF'
set -euo pipefail
ver=$1; shift
if ! /usr/local/bin/ollama --version 2>/dev/null | grep -q "$ver"; then
  command -v zstd >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -q zstd >/dev/null
  tmp=$(mktemp -d)
  # The release also carries ~2.5GB of CUDA libraries, useless on a Pi: skip them.
  curl -fsSL "https://github.com/ollama/ollama/releases/download/v$ver/ollama-linux-arm64.tar.zst" \
    | tar --zstd -x -C "$tmp" --exclude 'lib/ollama/cuda_*'
  systemctl stop ollama 2>/dev/null || true
  rm -rf /usr/local/lib/ollama
  cp -a "$tmp/lib/ollama" /usr/local/lib/ollama
  install -m 755 "$tmp/bin/ollama" /usr/local/bin/ollama
  rm -rf "$tmp"
fi
install -m 644 /tmp/ollama.service /etc/systemd/system/ollama.service
rm -f /tmp/ollama.service
systemctl daemon-reload
systemctl enable -q ollama
systemctl restart ollama
for i in $(seq 30); do curl -fs http://127.0.0.1:11434/api/version >/dev/null && break; sleep 1; done
echo "ollama $(ollama --version 2>&1 | tail -1); $(systemctl is-active ollama)"
for m in "$@"; do ollama pull "$m" >/dev/null 2>&1 && echo "pulled $m" || { echo "pull failed: $m" >&2; exit 1; }; done
ollama list
EOF
