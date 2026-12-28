# Sourced by the scripts: repo root, settings from .env (the environment wins), and helpers to reach the Pi.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

if [ -f "$root/.env" ]; then
  while IFS='=' read -r key val; do
    [[ $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    [ -n "${!key+x}" ] && continue
    if [[ $val =~ ^\'(.*)\'$ || $val =~ ^\"(.*)\"$ ]]; then val=${BASH_REMATCH[1]}; fi
    export "$key=$val"
  done < "$root/.env"
fi

pi=${PI:?set PI=user@host in .env (see .env.example)}
read -r -a ssh_opts <<< "${SSH_OPTS:-}"

pi_ssh() { ssh ${ssh_opts[@]+"${ssh_opts[@]}"} -o BatchMode=yes "$pi" "$@"; }
pi_scp() { scp ${ssh_opts[@]+"${ssh_opts[@]}"} -q "$@"; }
pi_rsync() { rsync -e "ssh ${SSH_OPTS:-}" --rsync-path='sudo rsync' "$@"; }
