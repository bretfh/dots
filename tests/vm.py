"""Boot the public examples on x86_64 KVM. Run python3 tests/vm.py [CASE ...]."""
import base64
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def sway_frame(display):
    """Exercise the actual key and check the requesting compositor's tree."""
    return [
        f"unset WAYLAND_DISPLAY; sway >~/sway-{display}.log 2>&1 & pid=$!; "
        f'export WAYLAND_DISPLAY=wayland-{display} SWAYSOCK="$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$pid.sock"; '
        'for i in $(seq 1 100); do test -S "$SWAYSOCK" && break; sleep .1; done; '
        f'kill -0 $pid || {{ tail ~/sway-{display}.log; false; }}',
        "sleep 2; wtype -M logo -k e -m logo",
        "for i in $(seq 1 100); do swaymsg -t get_tree | grep -q '\"app_id\": \"emacs\"' && break; sleep .2; done; "
        f"swaymsg -t get_tree | grep '\"app_id\": \"emacs\"' || {{ tail ~/sway-{display}.log ~/.local/state/emacs-daemon.log; false; }}",
        """test "$daemon" = "$(emacsclient -e '(emacs-pid)')" && """
        """emacsclient -e '(with-current-buffer "unsaved" (buffer-string))' | grep preserved""",
    ]


CASES = {
    "minimal": ("guest", ["hello", "dots-home explain account"]),
    "headless": ("guest", [
        "test ! -e ~/.config/niri/config.kdl",
        "dots-home run show-clock | grep -E '^[0-9]{2}:[0-9]{2}$'",
        "dots-home menu | grep '^show-clock ' | dots-home choose | grep -E '^[0-9]{2}:[0-9]{2}$'",
        "herd start clock",
    ]),
    "editor": ("guest", [
        "test ! -e ~/.config/dots/emacs-session",
        "dots-home run --dry-run open-editor | grep 'emacsclient -t'",
        "for i in $(seq 1 50); do emacsclient -e '(+ 20 22)' 2>/dev/null && break; sleep .2; done",
        "emacsclient -e '(+ 20 22)' | grep -x 42",
        "herd status emacs-daemon | grep emacs-daemon",
        # Exercise the startup race without relying on the speed of the VM.
        "herd stop emacs-daemon && ! emacsclient -a false -e t",
        "(sleep 2; herd start emacs-daemon) >/tmp/start.log 2>&1 & "
        """sh ~/.config/dots/emacs/emacsclient -e '(find-file-noselect "cold start.org")' && """
        """emacsclient -e '(buffer-live-p (get-buffer "cold start.org"))' | grep -x t""",
    ]),
    "remap": ("guest", [
        "test ! -e ~/.local/bin/dots-mode",
        "for n in $(seq 1 50); do test -S \"$XDG_RUNTIME_DIR/shepherd/socket\" && break; sleep 0.1; done",
        "herd remap-state remap-keys | grep -w inactive",
        "dots-home run --dry-run start-remap -- keys | grep -F 'herd start'",
        "! dots-home run --dry-run stop-remap -- unknown",
        "grep -q uinput /etc/udev/rules.d/70-dots-remaps.rules",
    ]),
    "picker": ("guest", [
        "export XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE=wayland WLR_BACKENDS=headless WLR_RENDERER=pixman",
        "grep -F \"fuzzel --terminal 'alacritty -e'\" ~/.config/niri/config.kdl",
        "grep -F \"fuzzel --terminal 'foot -e'\" ~/.config/sway/config",
        "XDG_CURRENT_DESKTOP=niri dots-home run --dry-run open-editor | grep 'alacritty -e vim'",
        "for i in $(seq 1 50); do daemon=$(emacsclient -e '(emacs-pid)' 2>/dev/null) && break; sleep .2; done",
        """emacsclient -e '(with-current-buffer (get-buffer-create "unsaved") (insert "preserved"))'""",
        *sway_frame(1),
        "swaymsg -t get_config | grep -F 'ctrl:swapcaps,numpad:mac'",
        "swaymsg -t get_config | grep -F 'client.focused #675072'",
        "dots-theme harbor",
        "swaymsg -t get_config | grep -F 'client.focused #746c63'",
        "swaymsg -t get_config | grep -F 'default_border pixel 1'",
        "wtype -M logo -k p -m logo",
        # Keep one virtual keyboard alive until the picker receives Return.
        'for i in $(seq 1 80); do test -e "$XDG_RUNTIME_DIR/fuzzel-wayland-1.lock" && break; sleep .1; done',
        "wtype -s 500 -d 75 mark-selection -s 400 -k Return -s 400",
        "for i in $(seq 1 50); do test -f ~/.picked && break; sleep .1; done; "
        "test -f ~/.picked || { tail ~/sway-1.log; false; }",
        "mv ~/.picked ~/.picked-from-menu && wtype -M logo -k g -m logo",
        "for i in $(seq 1 50); do test -f ~/.picked && break; sleep .1; done; "
        "test -f ~/.picked && test -f ~/.picked-from-menu",
        # Launch a real Terminal=true entry through Sway's application picker.
        "mkdir -p ~/.local/share/applications && "
        "printf '%s\\n' '[Desktop Entry]' 'Name=TestTerminalSelection' 'Type=Application' "
        "'Terminal=true' 'Exec=touch /home/guest/.terminal-picked' > ~/.local/share/applications/test.desktop",
        "wtype -M logo -k d -m logo",
        'for i in $(seq 1 80); do test -e "$XDG_RUNTIME_DIR/fuzzel-wayland-1.lock" && break; sleep .1; done',
        "wtype -s 500 -d 75 TestTerminalSelection -s 400 -k Return -s 400",
        "for i in $(seq 1 50); do test -f ~/.terminal-picked && break; sleep .1; done; "
        "test -f ~/.terminal-picked || { tail ~/sway-1.log; false; }",
        # A simultaneous second login must keep the daemon and choose its own socket.
        *sway_frame(2),
    ]),
    "desktop": ("guest", [
        "(for p in ls git rg fd jq mpv gammastep pavucontrol; do "
        "command -v \"$p\" || exit 1; done)",
        "dots-home explain pavucontrol | grep desktop-tools",
        "echo " + base64.b64encode((ROOT / "tests/lisps.el").read_bytes()).decode() +
        " | base64 -d > ~/lisps.el && emacs --batch -l default -l ~/lisps.el",
        "niri validate",
        "export XDG_CURRENT_DESKTOP=niri",
        "dots-home menu | grep '^open-editor '",
        "grep -F 'dots-home menu | fuzzel --dmenu | dots-home choose' ~/.config/niri/config.kdl",
        "grep -F 'Mod4+P' ~/.config/sway/config",
        "printf 'untrusted; exit 0' | dots-home choose; test $? = 1",
        "dots-home choose </dev/null",
        "XDG_CURRENT_DESKTOP=sway dots-home run --dry-run open-editor -- 'a file.org'",
        "dots-home explain Mod+E | grep -i emacs",
        "test -s ~/.config/sway/config",
        "login=$(sed -n 's/^Exec=\\([^ ]*\\) .*/\\1/p' /run/current-system/profile/share/wayland-sessions/sway.desktop); "
        "test -x \"$login\" && \"$login\" sh -c 'test \"$EDITOR\" = vim'",
        "XDG_CURRENT_DESKTOP=sway dots-home run --dry-run open-editor | grep -i vim",
    ]),
    "agents": ("guest", [
        "niri validate",
        "test -s ~/.claude/skills/dots/reference.md && test -s ~/.claude/CLAUDE.md",
        "grep -q dots ~/.config/claude-code/mcp.json",
        "test ! -e ~/.qwen/QWEN.md && test ! -e ~/.qwen/skills/dots",
        "grep -q small ~/.config/qwen-code/settings.json && ! grep -q mcpServers ~/.config/qwen-code/settings.json",
        "dots-home explain small | grep -i qwen",
        "dots-home run --dry-run start-model -- small",
        "! dots-home run --dry-run start-model -- missing",
        "herd status model-small | grep model-small",
    ]),
    "maintainer": ("maintainer", [
        "id writer && test ! -e /etc/codex/config.toml",
        "grep -q mcp_servers.dots ~/.codex/config.toml && ! grep -q model_providers ~/.codex/config.toml",
        "test -s ~/.agents/skills/dots/reference.md",
    ]),
    "writer": ("writer", [
        "id maintainer && test ! -e /etc/codex/config.toml",
        "grep -q model_providers.local ~/.codex/config.toml && ! grep -q mcp_servers ~/.codex/config.toml",
        "test ! -e ~/.agents/skills/dots",
    ]),
    "stumpwm": ("guest", [
        "test -e /run/current-system/profile/share/xsessions/stumpwm.desktop",
        "id -nG | grep -w netdev && command -v nmcli && command -v ssh",
        "test ! -e ~/.ssh/config && test -S \"$SSH_AUTH_SOCK\" && "
        "ssh-add -l 2>&1 | grep -F 'The agent has no identities'",
        "ssh-keygen -q -t ed25519 -N '' -f ~/guest-test && ssh-add ~/guest-test && "
        "ssh-add -L | grep -F -f ~/guest-test.pub >/dev/null",
        """sbcl --noinform --non-interactive --eval '(require :asdf)' --eval '(asdf:load-system :slynk)'""",
        "export DISPLAY=:87 XDG_CURRENT_DESKTOP=stumpwm XDG_SESSION_TYPE=x11",
        "Xvfb :87 -screen 0 1280x720x24 -nolisten tcp >~/x.log 2>&1 & sleep 2; "
        "xdotool getdisplaygeometry || { tail -20 ~/x.log; false; }",
        "stumpwm >~/wm.log 2>&1 & pid=$!; sleep 4; "
        "kill -0 $pid && pgrep -x dunst && pgrep -x xss-lock || { tail -18 ~/wm.log; false; }",
        "dots-home run --dry-run open-editor | grep -F 'alacritty -e vim'",
        "xdotool key super+d; sleep 2; pgrep -x rofi || { tail ~/wm.log; false; }",
        "xdotool key Escape; sleep 1; xdotool key super+p; sleep 2; pgrep -af '^rofi -dmenu'",
    ]),
    "server": ("root", ["herd status guix-publish", "grep -i ':1F90 ' /proc/net/tcp*"]),
}


def build(case, user):
    site = "multi-user" if case in ("maintainer", "writer") else case
    directory = ROOT / ("tests/fixtures" if case in ("remap", "editor", "picker", "stumpwm") else "examples") / site
    cmd = [ROOT / "bin/dots", "build", "vm", "--site", directory]
    if user != "root":
        cmd.extend(["--user", user])
    env = {k: v for k, v in os.environ.items() if not k.startswith("DOTS_")}
    return Path(subprocess.check_output(cmd, env=env, text=True).strip())


def qemu(launcher):
    # The Guix launcher uses the real store for its guest filesystem. Make the
    # share read-only and connect only the guest serial port to our test driver.
    args = shlex.split(launcher.read_text().split("\nexec ", 1)[1])
    if not (args[0].endswith("/qemu-system-x86_64") and args[1] == "-nographic"
            and args[-1] == "$@" and args.count("-virtfs") == 1):
        raise ValueError("Unexpected Guix launcher")
    share = args.index("-virtfs") + 1
    if "path=/gnu/store," not in args[share]:
        raise ValueError("Unexpected guest share")
    args[share] += ",readonly=on"
    args[args.index("-m") + 1] = "4096"
    return args[:-1] + ["-smp", "4", "-nic", "none", "-monitor", "none",
                        "-serial", "stdio", "-no-reboot"]


def check(case, launcher):
    user, probes = CASES[case]
    host = "cache" if case == "server" else "demo"
    with tempfile.TemporaryFile() as log, subprocess.Popen(
            qemu(launcher), stdin=subprocess.PIPE, stdout=log, stderr=subprocess.STDOUT) as vm:
        pos = 0

        def expect(pattern):
            nonlocal pos
            deadline = time.monotonic() + 120
            while time.monotonic() < deadline:
                data = os.pread(log.fileno(), 4 << 20, pos)
                match = re.search(pattern.encode(), data)
                if match:
                    pos += match.end()
                    return match
                if vm.poll() is not None:
                    break
                time.sleep(.2)
            raise RuntimeError(case, pattern, data[-700:])

        def send(line):
            vm.stdin.write((line + "\n").encode())
            vm.stdin.flush()

        def login(name):
            expect(host + " login:")
            send(name)
            expect(name + "@" + host)
            send("stty -echo")

        def run(command):
            start = pos
            send(command + "; printf '\\nRESULT=%d\\n' $?")
            if expect("RESULT=([0-9]+)").group(1) != b"0":
                raise RuntimeError(case, command, os.pread(log.fileno(), pos - start, start)[-800:])

        try:
            login("root")
            run('test "$(tty)" = /dev/ttyS0 && grep -q root=/dev/vda1 /proc/cmdline')
            if user != "root":
                run("passwd -d " + user)
                send("exit")
                login(user)
                run('export PATH="$HOME/.local/bin:$PATH" && dots-home commands')
            for probe in probes:
                run(probe)
            if user != "root":
                send("exit")
                login("root")
            send("herd stop root")
            if vm.wait(timeout=45):
                raise RuntimeError(case, "unclean shutdown")
        finally:
            if vm.poll() is None:
                vm.kill()
    print(case, "passed", launcher, flush=True)


if __name__ == "__main__":
    for example in sys.argv[1:] or CASES:
        check(example, build(example, CASES[example][0]))
