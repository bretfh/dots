#!/bin/sh
# Run from any directory. The public suite needs Guix and no site checkout.
set -eu
cd "$(dirname "$0")/.."
unset DOTS_SITE DOTS_USER DOTS_HOSTNAME DOTS_SOURCE DOTS_LOAD_PATH HARBOR
case "$*" in
  ''|--build) ;;
  *) echo 'usage: sh tests/check.sh [--build]' >&2; exit 2 ;;
esac
guix repl -L "$PWD/src" tests/modules.scm
for suite in site desktop mode agents contracts introspection shared browser host-apps integration; do
  guix repl -L "$PWD/src" "tests/$suite.scm"
done
DOTS_SITE="$PWD/examples" DOTS_HOSTNAME=laptop DOTS_USER=ada \
  guix repl -L "$PWD/src" tests/acceptance.scm
DOTS_SITE="$PWD/examples/server" DOTS_HOSTNAME=cache \
  guix repl -L "$PWD/src" tests/acceptance.scm
sh tests/init.sh
sh tests/import.sh
if [ "$#" -gt 0 ]; then
  sh tests/emacs.sh
  sh tests/generation.sh
  cli=$(guix build -L "$PWD/src" dots-cli)/bin/dots
  "$cli" build vm --example
  DOTS_SITE="$PWD/examples/server" "$cli" build vm --host cache
fi
