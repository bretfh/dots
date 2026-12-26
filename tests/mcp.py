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
model, commands, start, editor, desktop, qwen = (json.loads(r["content"][0]["text"]) for r in results[:-1])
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
request = {"jsonrpc": "2.0", "method": "tools/call", "id": 100,
           "params": {"name": "snapshot", "arguments": {"generation": home}}}
reply = json.loads(subprocess.check_output([cli, "mcp", "--site", site],
                   input=json.dumps(request) + "\n", env=env, text=True))["result"]
assert not reply.get("isError"), reply
built = json.loads(reply["content"][0]["text"])
assert snapshot["commands"] == built["commands"] == commands["commands"]
print("Built Home, checkout and MCP agree on the selected commands")

# Both clients keep the owner's instructions. Only the participating one
# receives generated instructions. Build through the same Guix entry point.
with tempfile.TemporaryDirectory(prefix="dots-instructions-") as tmp:
    Path(tmp, "site.scm").write_text("""(use-modules (dots) (guix gexp))
(define guest
  (user #:name "guest"
        #:desktop (desktop (instructions (plain-file "notes.md" "Local site rules.")))
        #:agents (list claude-code (agent qwen-code #:servers '() #:skills '()))
        #:agent-tools (site-tools)))
(site #:machines (list (machine #:host "demo" #:users (list guest))))
""")
    output = subprocess.check_output([cli, "build", "home", "--site", tmp], env=env, text=True)
    files = Path(output.strip()) / "files"
    assigned = (files / ".claude/CLAUDE.md").read_text()
    assert assigned.startswith("Local site rules.\n\n") and tmp in assigned
    assert (files / ".qwen/QWEN.md").read_text() == "Local site rules."
print("Site instructions survive both opt-in and opt-out")
