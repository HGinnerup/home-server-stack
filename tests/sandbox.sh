#!/usr/bin/env bash
# Helpers for the checks: a throwaway copy of the stack with every .env filled with fixed test values.
# Nothing here touches Docker containers, the tailnet or the real .env files.

# sandbox_new SRC: copy the stack at SRC (without .git and local files) to a new temp folder; prints its path.
sandbox_new() {
  local src=$1 dest
  dest=$(mktemp -d "${TMPDIR:-/tmp}/stack-test.XXXXXX")
  tar -C "$src" --exclude=./.git --exclude=./.env --exclude='./modules/*/.env' --exclude=./modules.enabled \
    --exclude=./extensions --exclude=./tests --exclude=./.board --exclude=./.devtool -cf - . | tar -C "$dest" -xf -
  mkdir -p "$dest/extensions"
  printf '%s' "$dest"
}

# sandbox_fill FILE...: create each .env from its .env.example, every blank or generated value set to test-<KEY>.
sandbox_fill() {
  local example
  for example in "$@"; do
    [[ -f $example ]] || continue
    sed -E 's/^([A-Za-z_][A-Za-z0-9_]*)=[[:space:]]*(#.*)?$/\1=test-\1/' "$example" >"${example%.example}"
  done
}

# sandbox_env ROOT: fill the root's, the extensions' and every module's .env; data paths go to fixed folders.
sandbox_env() {
  local root=$1
  sandbox_fill "$root/.env.example" "$root"/extensions/*/.env.example \
    "$root"/modules/*/.env.example "$root"/extensions/*/modules/*/.env.example
  sed -i -E 's|^BASE_PATH=.*|BASE_PATH=/srv/stack-test|; s|^STACK_MOUNT_MARKER=.*|STACK_MOUNT_MARKER=|' "$root/.env"
}

# sandbox_add_ext SRC ROOT [NAME]: copy the extension at SRC (without .git and .env files) to ROOT/extensions/NAME.
sandbox_add_ext() {
  local src=$1 root=$2 name=${3:-$(basename "$1")}
  mkdir -p "$root/extensions/$name"
  tar -C "$src" --exclude=./.git --exclude=.env -cf - . | tar -C "$root/extensions/$name" -xf -
}
