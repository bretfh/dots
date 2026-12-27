"""Exercise the packaged Eww panel and broker in the disposable Dots guest.

Requires the Nonguix channel for Babashka."""
from pathlib import Path
import subprocess

import vm

site = vm.ROOT / "tests/fixtures/eww"
launch = vm.ROOT / "bin/dots"
panels = [
    "for i in $(seq 1 80); do eww active-windows 2>/dev/null | grep -q bar && break; sleep .2; done; "
    "eww active-windows | grep bar && eww active-windows | grep echo || "
    "{ tail -25 ~/.cache/eww/*.log; false; }",
    *(f"eww open {popup} && eww active-windows | grep {popup} && eww close {popup}"
      for popup in ("audioctl", "netctl", "mediactl", "ctlpanel", "calendar", "windows")),
]
vm.CASES["eww"] = ("guest", [
    "niri validate && grep -q 'eww open-many echo bar' ~/.config/niri/config.kdl",
    "export XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE=wayland WLR_BACKENDS=headless WLR_RENDERER=pixman",
    'unset WAYLAND_DISPLAY; sway >~/sway.log 2>&1 & pid=$!; '
    'export WAYLAND_DISPLAY=wayland-1 SWAYSOCK="$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$pid.sock"',
    *panels,
    "for i in $(seq 1 40); do eww get desk | grep -q is_focused && break; sleep .2; done; "
    "eww get desk | grep is_focused",
    "swaymsg workspace 3; for i in $(seq 1 40); do eww get desk | grep -q '\"idx\":\"3\"' && break; sleep .2; done; "
    "eww get desk | grep '\"idx\":\"3\"'",
    # Eww uses one socket per configuration, so finish the first session's
    # client before checking Niri nested on Sway's headless output.
    "eww kill; export XDG_CURRENT_DESKTOP=niri; unset SWAYSOCK; "
    "niri >/tmp/niri.log 2>&1 & niri_pid=$!",
    *panels,
    "for i in $(seq 1 40); do eww get desk | grep -q niri && break; sleep .2; done; "
    "eww get desk | grep niri | grep is_focused",
    'eww kill; kill "$niri_pid"; wait "$niri_pid" || :; kill "$pid"; wait "$pid" || :',
    "unset WAYLAND_DISPLAY SWAYSOCK NIRI_SOCKET; export XDG_SESSION_TYPE=x11 DISPLAY=:96 XDG_CURRENT_DESKTOP=stumpwm; "
    "Xvfb :96 -screen 0 1280x800x24 >/tmp/xvfb.log 2>&1 & sleep 1; "
    "stumpwm >~/wm.log 2>&1 & pid=$!; sleep 4; kill -0 $pid || { tail ~/wm.log; false; }",
    *panels,
    "for i in $(seq 1 40); do eww get desk | grep -q is_focused && break; sleep .2; done; "
    "kill -0 $pid && eww get desk | grep is_focused",
    "eww kill",
])


if __name__ == "__main__":
    launcher = subprocess.check_output(
        [launch, "build", "vm", "--site", site, "--user", "guest"], text=True)
    vm.check("eww", Path(launcher.strip()))
