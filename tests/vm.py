"""Boot the public examples on x86_64 KVM. Run python3 tests/vm.py [CASE ...]."""
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CASES = {
    "minimal": ("guest", ["hello", "dots-home explain account"]),
    "headless": ("guest", [
        "test ! -e ~/.config/niri/config.kdl",
        "dots-home run show-clock | grep -E '^[0-9]{2}:[0-9]{2}$'",
        "herd start clock",
    ]),
    "remap": ("guest", [
        "test ! -e ~/.local/bin/dots-mode",
        "for n in $(seq 1 50); do test -S \"$XDG_RUNTIME_DIR/shepherd/socket\" && break; sleep 0.1; done",
        "herd profile-state remap-keys | grep -w inactive",
        "dots-home run --dry-run start-remap -- keys | grep -F 'herd start'",
        "! dots-home run --dry-run stop-remap -- unknown",
        "grep -q uinput /etc/udev/rules.d/70-dots-remaps.rules",
    ]),
    "desktop": ("guest", [
        "niri validate",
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
    "server": ("root", ["herd status guix-publish", "grep -i ':1F90 ' /proc/net/tcp*"]),
}


def build(case, user):
    site = "multi-user" if case in ("maintainer", "writer") else case
    directory = ROOT / ("tests/fixtures" if case == "remap" else "examples") / site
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
