#!/usr/bin/env bash
# Download a ZIM onto the Pi and register it in the Kiwix library.
# Usage: scripts/add-zim.sh <zim-url> [category-folder]
set -euo pipefail
. "$(dirname "$0")/common.sh"

url=${1:?ZIM download URL}
folder=${2:-misc}
file=$(basename "$url")

pi_ssh bash -s -- "$url" "$folder" "$file" <<'EOF'
set -euo pipefail
url=$1; folder=$2; file=$3
dir=/srv/library/zim/$folder
sudo mkdir -p "$dir"
need=$(curl -sIL "$url" | awk 'tolower($1)=="content-length:"{n=$2} END{print n+0}')
free=$(df --output=avail -B1 /srv/library | tail -1)
if [ "$need" -gt 0 ] && [ $((free - need)) -lt $((15*1024*1024*1024)) ]; then
  echo "refusing: $file needs $need bytes and would leave under 15GB free" >&2; exit 1
fi
sudo curl -fL --retry 5 -C - -o "$dir/$file.part" "$url"
sudo mv "$dir/$file.part" "$dir/$file"
sudo kiwix-manage /srv/library/library.xml add "$dir/$file"
sudo python3 -I /usr/local/lib/localpi/make-kiwix-index.py /srv/library/library.xml /srv/library/generated/kiwix-index.html
echo "added $dir/$file ($(du -h "$dir/$file" | cut -f1)); free now $(df -h --output=avail /srv/library | tail -1)"
EOF
