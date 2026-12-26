#!/bin/sh
# Compare actual Homes without switching the invoking account.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/dots-generation.XXXXXX")
trap 'rm -f "$work/.guix-home"; rmdir "$work"' EXIT
build_home() {
  guix home build -e "(begin (use-modules (gnu home) (gnu services) (gnu home services))
    (home-environment (services (list
      (simple-service 'probe home-environment-variables-service-type '((\"DOTS_PROBE\" . \"$1\")))))))"
}
before=$(build_home before)
after=$(build_home after)
test "$before" != "$after"
ln -s "$before" "$work/.guix-home"
compare_home() {
  printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"diff","arguments":{"generation":"%s"}}}\n' "$1" |
    HOME="$work" bin/dots mcp --site "$PWD/examples/agents"
}
compare_home "$after" | grep -F setup-environment
if compare_home "$before" | grep -F setup-environment; then exit 1; fi
