#!/usr/bin/env bash
# run.sh: the stack's checks. Each runs ./stack in a throwaway copy with test values (no containers are
# started, nothing on the tailnet is touched); needs bash and docker compose. Exits non-zero on a failure.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=sandbox.sh
source "$here/sandbox.sh"
src=$(cd "$here/.." && pwd)
fails=0 root=""
trap '[[ -n $root ]] && rm -rf "$root"' EXIT

st() { STACK_YES=1 TAILSCALE=echo "$root/stack" "$@" 2>&1; }
fresh() { [[ -n $root ]] && rm -rf "$root"; root=$(sandbox_new "$src"); sandbox_env "$root"; }
with_demo() { sandbox_add_ext "$here/fixtures/demo" "$root" "${1:-demo}"; sandbox_env "$root"; }
ok()   { printf 'ok    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n' "$1"; printf '%s\n' "$2" | sed 's/^/      /'; fails=$((fails + 1)); }
# expect NAME OUTPUT PATTERN / expect_not: the output does (not) match the extended regex.
expect()     { if grep -qE -- "$3" <<<"$2"; then ok "$1"; else fail "$1" "$2"; fi; }
expect_not() { if grep -qE -- "$3" <<<"$2"; then fail "$1" "$2"; else ok "$1"; fi; }

# --- the core alone
fresh
out=$(st extensions);                  expect "core: no extensions listed" "$out" '^no extensions'
out=$(st list);                        expect_not "core: list has no extension module" "$out" ' demo '
st enable core >/dev/null
out=$(st config);                      expect "core: config of the enabled modules" "$out" '^ok: core$'

# --- loading an extension
with_demo
out=$(st extensions);                  expect "load: extensions lists it with its module" "$out" '^demo +demo$'
out=$(st list);                        expect "load: list shows its module" "$out" '^ +demo +10 +Test extension module$'
out=$(st enable demo);                 expect "load: enable it" "$out" '^\* +demo '
[[ -f $root/extensions/demo/.env && -f $root/extensions/demo/modules/demo/.env ]] &&
  ok "load: enable creates the extension's and the module's .env" || fail "load: .env files" "$(ls -a "$root/extensions/demo")"
sandbox_env "$root"
out=$(st compose demo config)
expect "load: \${STACK_LIB} reaches the core's lib/" "$out" 'image: thrnz/docker-wireguard-pia'
expect "load: the extension's .env is layered (refers to the root's BASE_PATH)" "$out" 'source: /srv/stack-test/shared'
expect "load: the module's own .env is layered" "$out" 'DEMO_OWN: test-DEMO_OWN'
out=$(st config demo);                 expect "load: config checks it" "$out" '^ok: demo$'
out=$(st up --dry-run);                expect "load: up starts it as its own project" "$out" 'docker compose -p stack-demo up'
out=$(st serve apply --dry-run);       expect "load: serve publishes its SERVE entries" "$out" 'svc:demo --https=443'

# --- leaving it out again
rm -rf "$root/extensions/demo"
out=$(st list)
expect "leave out: list flags the enabled module as missing" "$out" '^! +demo +enabled, but in no module folder'
expect "leave out: list counts no RAM for it" "$out" 'enabled modules: 60 MB'
out=$(st up --dry-run);                expect "leave out: up refuses a partial list" "$out" 'modules.enabled names demo, in no module folder'
expect_not "leave out: up starts nothing" "$out" 'docker compose'
out=$(st disable demo);                expect "leave out: disable drops it" "$out" 'disabled: demo'
out=$(st up --dry-run);                expect "leave out: then up runs the rest" "$out" 'docker compose -p stack-core up'

# --- refused extensions
fresh; with_demo; sandbox_add_ext "$here/fixtures/demo" "$root" other
out=$(st list);                        expect "refuse: the same module name in two places" "$out" 'module demo is in both'
fresh; with_demo
sed -i 's|/demo/data|/elsewhere/data|' "$root/extensions/demo/modules/demo/compose.yaml"
st enable demo >/dev/null
out=$(st config demo);                 expect "refuse: data outside its own \${CONFIG_PATH} folder" "$out" 'data must live in'

echo
if ((fails)); then echo "$fails check(s) failed"; exit 1; fi
echo "all checks passed"
