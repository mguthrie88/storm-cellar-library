#!/usr/bin/env bash
# Download every ZIM in a manifest (folder, name, url, size_gb; tab-separated) into /srv/library and register it.
# Runs on the Pi as root. Skips files already present; resumes partial downloads; stops before the card drops under 15GB free.
set -uo pipefail

manifest=${1:?manifest path}
lib=/srv/library
reserve=$((15*1024*1024*1024))
fail=0

while IFS=$'\t' read -r folder name url _size; do
  [ -z "${url:-}" ] && continue
  case "$folder" in \#*|MISSING) continue ;; esac
  file=$(basename "$url")
  dir=$lib/zim/$folder
  mkdir -p "$dir"
  if [ -f "$dir/$file" ]; then echo "skip   $file (present)"; continue; fi

  need=$(curl -sIL "$url" | awk 'tolower($1)=="content-length:"{n=$2} END{print n+0}')
  have=$(stat -c %s "$dir/$file.part" 2>/dev/null || echo 0)
  free=$(df --output=avail -B1 "$lib" | tail -1)
  if [ $((free - (need - have))) -lt $reserve ]; then
    echo "STOP   $file needs $need bytes; would leave under 15GB free"; exit 2
  fi

  echo "get    $file ($((need/1024/1024)) MiB) $(date '+%F %T')"
  if curl -fsSL --retry 10 --retry-delay 30 --retry-all-errors -C - -o "$dir/$file.part" "$url"; then
    mv "$dir/$file.part" "$dir/$file"
    kiwix-manage "$lib/library.xml" add "$dir/$file" && echo "added  $file $(date '+%F %T')"
  else
    echo "FAIL   $file"; fail=1
  fi
done < "$manifest"

python3 -I /usr/local/lib/localpi/make-kiwix-index.py "$lib/library.xml" "$lib/generated/kiwix-index.html"
echo "done   $(date '+%F %T') free=$(df -h --output=avail "$lib" | tail -1)"
exit $fail
