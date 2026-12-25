#!/bin/sh
# Use the same Lisp dependencies and source registry as the Harbor checkout.
set -eu
export DOTS_GENERATION=${1:?Pass a built Home with Harbor store path}
test -f "$DOTS_GENERATION/files/.config/harbor/help.lisp"
test_file="$PWD/tests/harbor-help.lisp"
cd "${HARBOR:?Set HARBOR to the Harbor checkout}"
guix shell -m manifest.scm -- sh -c '
  export LD_LIBRARY_PATH="$GUIX_ENVIRONMENT/lib"
  export CL_SOURCE_REGISTRY="$PWD//:$GUIX_ENVIRONMENT/share/common-lisp//"
  export ASDF_OUTPUT_TRANSLATIONS="/:$HOME/.cache/common-lisp/harbor/"
  exec sbcl --no-userinit --non-interactive --eval "(require :asdf)" \
       --eval "(asdf:load-system :harbor/all)" --load "$1"
' sh "$test_file"
