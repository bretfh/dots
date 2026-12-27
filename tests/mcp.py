"""Exercise the public stdio server against the same site as the CLI."""
import json
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
site = root / "examples/agents"
cli = root / "bin/dots"
env = {k: v for k, v in os.environ.items() if not k.startswith("DOTS_")}
calls = [
    ("explain", {"name": "small"}),
    ("commands", {}),
    ("plan-command", {"name": "start-model", "value": "small"}),
    ("plan-command", {"name": "open-editor", "session": "niri", "value": "a file.org"}),
    ("desktop", {}),
    ("component", {"name": "qwen"}),
    ("question", {"name": "user-desktop"}),
    ("explain", {"name": "Mod+A"}),
    ("plan-command", {"name": "stop-model", "value": "missing"}),
]
requests = "".join(json.dumps({
    "jsonrpc": "2.0", "method": "tools/call", "id": i,
    "params": {"name": name, "arguments": args},
}) + "\n" for i, (name, args) in enumerate(calls))
response = subprocess.check_output([cli, "mcp", "--site", site], env=env,
                                   input=requests, text=True, timeout=180)
rows = [json.loads(line) for line in response.splitlines()]
assert [row["id"] for row in rows] == list(range(len(calls)))
results = [row["result"] for row in rows]
assert results[-1]["isError"] and "small" in results[-1]["content"][0]["text"]
for result in results[:-1]:
    assert not result.get("isError"), result
model, commands, start, editor, desktop, qwen, question, shortcut = (
    json.loads(r["content"][0]["text"]) for r in results[:-1])
assert question["doc"] and any(m["doc"] == question["doc"] for m in question["methods"])
assert shortcut["matches"][0]["operation"] == "open-agent"
assert any(c["name"] == "open-agent" and "Mod+A" in c["bindings"]
           and c["provider"] == "claude" for c in commands["commands"])
clients = {a["name"]: a for a in desktop["roles"]["agents"]}
assert clients["claude"]["servers"] == ["dots"] and not clients["claude"]["models"]
for client in (clients["qwen"], qwen):
    assert client["models"] == ["small"] and not client["skills"] and not client["servers"]
assert model["matches"][0]["agents"] == ["qwen"]
assert start["argument"] == "model-small" and start["entry"] in commands["commands"]
assert editor["argument"] == "a file.org"
report = json.loads(subprocess.check_output([cli, "commands", "--json", "--site", site], env=env))
assert report["commands"] == commands["commands"]
print("Site CLI and MCP agree on commands, selection and arguments")

home = subprocess.check_output([cli, "build", "home", "--site", site], env=env, text=True).strip()
snapshot = json.loads(subprocess.check_output(
    [cli, "--generation", home, "commands", "--json"], env=env))
queries = [
    ("snapshot", {}),
    ("commands", {}),
    ("plan-command", {"name": "start-model", "value": "small"}),
    ("plan-command", {"name": "open-editor", "session": "niri", "value": "a file.org"}),
    ("plan-command", {"name": "start-model", "value": "missing"}),
]
requests = "".join(json.dumps({
    "jsonrpc": "2.0", "method": "tools/call", "id": i,
    "params": {"name": name, "arguments": dict(args, generation=home)},
}) + "\n" for i, (name, args) in enumerate(queries))
# Use a different site. Generation queries must ignore current declarations.
reply = subprocess.check_output([cli, "mcp", "--site", root / "examples/server"],
                                input=requests, env=env, text=True)
results = [json.loads(line)["result"] for line in reply.splitlines()]
assert results[-1]["isError"] and "small" in results[-1]["content"][0]["text"]
assert not any(r.get("isError") for r in results[:-1]), results
built, listed, model_plan, editor_plan = (json.loads(r["content"][0]["text"]) for r in results[:-1])
assert snapshot["commands"] == built["commands"] == listed["commands"] == commands["commands"]
assert model_plan == start and editor_plan == editor
reader = Path(home) / "files/.local/bin/dots-home"
dry = subprocess.check_output([reader, "run", "--dry-run", "start-model", "--", "small"],
                              env=env, text=True)
assert "herd start" in dry and "small" in dry
print("Built Home, checkout and MCP agree on commands and plans")

# Site notes survive both choices. Qwen resolves imports relative to QWEN.md.
with tempfile.TemporaryDirectory(prefix="dots-instructions-") as tmp:
    def build_instructions(qwen):
        Path(tmp, "site.scm").write_text(f"""(use-modules (dots) (guix gexp))
(define guest
  (user #:name "guest"
        #:instructions (plain-file "notes.md" "Local site rules.")
        #:agents (list claude-code {qwen})
        #:agent-tools (site-tools)))
(site (machine #:host "demo" #:users (list guest)))
""")
        output = subprocess.check_output([cli, "build", "home", "--site", tmp], env=env, text=True)
        return Path(output.strip()) / "files"

    files = build_instructions("(agent qwen-code #:servers '() #:skills '())")
    assigned = (files / ".claude/CLAUDE.md").read_text()
    skill = (files / ".claude/skills/dots/SKILL.md").read_text()
    assert assigned.startswith("Local site rules.\n\n") and tmp in assigned
    assert "load the dots skill first" in assigned
    assert (files / ".qwen/QWEN.md").read_text() == "Local site rules."

    qwen = build_instructions("qwen-code") / ".qwen"
    instructions = (qwen / "QWEN.md").read_text()
    assert instructions.startswith("Local site rules.\n\n")
    assert instructions.splitlines().count("@./skills/dots/SKILL.md") == 1
    assert (qwen / "skills/dots/SKILL.md").read_text() == skill
print("Site instructions survive both opt-in and opt-out")

# Exercise the actual example delivered to the client, including both logins.
example = skill.split("```scheme\n", 1)[1].split("\n```", 1)[0]
with tempfile.TemporaryDirectory(prefix="dots-skill-") as tmp:
    Path(tmp, "site.scm").write_text(example)
    for user, editor in (("owner", "emacs"), ("writer", "vim")):
        output = subprocess.check_output(
            [cli, "build", "home", "--site", tmp, "--user", user], env=env, text=True)
        reader = Path(output.strip()) / "files/.local/bin/dots-home"
        for session in ("niri", "sway"):
            login = dict(env, XDG_CURRENT_DESKTOP=session)
            menu = subprocess.check_output([reader, "menu"], env=login, text=True)
            assert any(line.startswith("today ") for line in menu.splitlines()) == (user == "writer")
            plan = subprocess.check_output(
                [reader, "run", "--dry-run", "open-editor"], env=login, text=True)
            assert editor in plan
print("Both Homes in the installed Dots skill example build with their declared choices")
