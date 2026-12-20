#!/usr/bin/env bash
# render.sh SRC [EXTENSION...]: everything ./stack produces for a sandbox copy of SRC with all modules
# enabled (list, help, the compose config of every module, the dry-run commands), with the sandbox's path
# replaced by <ROOT>. Each EXTENSION folder is copied into the sandbox's extensions/. Used to compare the
# stack before and after a change: diff <(tests/render.sh old) <(tests/render.sh new ext).
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=sandbox.sh
source "$here/sandbox.sh"
src=$(cd "$1" && pwd); shift
root=$(sandbox_new "$src")
trap 'rm -rf "$root"' EXIT
for ext in "$@"; do sandbox_add_ext "$ext" "$root"; done
sandbox_env "$root"
st() { STACK_YES=1 TAILSCALE=echo "$root/stack" "$@" 2>&1; }
mods=$(st list | awk 'NR > 1 && NF >= 3 && $1 ~ /^[a-z]/ {print $1}')
{
  st enable $mods >/dev/null
  echo "## list"; st list | sed -E 's/of [0-9]+ MB on this host/of <RAM> MB on this host/'
  echo "## help"; st help
  for m in $mods; do echo "## config $m"; st compose "$m" config; done
  echo "## up --dry-run"; st up --dry-run
  echo "## serve apply --dry-run"; st serve apply --dry-run
} | sed "s|$root|<ROOT>|g; s|$src|<ROOT>|g"
