#!/bin/sh
# Runs the packaged Harbor on a disposable port and connects from batch Emacs.
set -eu
profile=${1:-$HOME/.guix-home}
export HARBOR_CONFIG="$PWD/tests/harbor-connect.lisp"
export TEST_REGISTRY="$profile/files/.config/harbor/registry.lisp"
export TEST_CLIENT="$PWD/tests/harbor-connect.el"
export HARBOR_CONNECT_EL="$profile/files/.config/harbor/connect.el"
export TEST_SLY=$(echo "$profile"/profile/share/emacs/site-lisp/sly-[0-9]*)
export TEST_SLY_ASDF=$(echo "$profile"/profile/share/emacs/site-lisp/sly-asdf-*)
unset WAYLAND_DISPLAY WAYLAND_SOCKET
unset HARBOR_FOLLOWS
timeout -k 1 20 "$profile/profile/bin/harbor"
