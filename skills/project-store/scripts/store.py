"""Record artifact ownership and report live usage. No deletion operations."""
import argparse
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess

def measure(path):
    """Fingerprint metadata, without opening artifact contents or following links."""
    top = path.lstat()
    if stat.S_ISLNK(top.st_mode):
        raise ValueError("symlink")
    digest = hashlib.sha256()
    size = files = shared = 0
    pending = [path]
    while pending:
        item = pending.pop()
        info = item.lstat()
        if info.st_dev != top.st_dev or (item != path and os.path.ismount(item)):
            raise ValueError("mount boundary")
        digest.update(os.fsencode(str(item.relative_to(path))) + b"\0")
        digest.update(str((info.st_dev, info.st_ino, info.st_mode, info.st_size,
                           info.st_mtime_ns, info.st_ctime_ns)).encode())
        if stat.S_ISDIR(info.st_mode):
            pending.extend(sorted(item.iterdir()))
        else:
            files += 1
            if info.st_nlink > 1:
                shared += 1
                continue
        size += info.st_blocks * 512
    return dict(bytes=size, files=files, shared=shared, fingerprint=digest.hexdigest())

def artifact(root, name):
    path = root / name
    if (path == root or not path.is_relative_to(root) or ".." in path.parts
            or ".git" in path.relative_to(root).parts or path.resolve() != path
            or path.is_mount()):
        raise ValueError("use a project child without symlinks, mounts or .git")
    return path

def report(root, row):
    result = dict(row)
    try:
        path = artifact(root, row["path"])
        current = measure(path)
        result["status"] = ("unchanged" if current == row["snapshot"] else "changed")
        result["current"] = current
        if (root / ".git").exists():
            tracked = subprocess.run(["git", "--literal-pathspecs", "ls-files", "-z",
                                      "--", row["path"]], cwd=root, stdout=subprocess.PIPE)
            result["tracked"] = tracked.stdout.count(b"\0") if tracked.returncode == 0 else None
    except FileNotFoundError:
        result["status"] = "missing"
    except (OSError, ValueError, RuntimeError) as e:
        result["status"] = "inspect manually: " + str(e)
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    commands = parser.add_subparsers(dest="action", required=True)
    record = commands.add_parser("record")
    record.add_argument("path")
    record.add_argument("--kind", choices=["cache","scratch","evidence","deliverable"], required=True)
    for key in ["agent", "purpose", "rebuild"]:
        record.add_argument("--"+key, required=True)
    show = commands.add_parser("show")
    show.add_argument("--json", action="store_true")
    show.add_argument("--scan", help="list unindexed immediate children of a directory")
    args = parser.parse_args()
    root = args.project.resolve(strict=True)
    if not root.is_dir():
        parser.error("project must be a directory")
    state = Path(os.getenv("XDG_STATE_HOME") or Path.home()/".local/state")/"project-store"
    index = state / (hashlib.sha256(os.fsencode(root)).hexdigest()+".jsonl")
    if args.action == "record":
        path = artifact(root, args.path)
        if not (path.is_file() or path.is_dir()) or state.resolve().is_relative_to(path):
            parser.error("expected an existing project artifact outside the index")
        row = dict(project=str(root), path=str(path.relative_to(root)), kind=args.kind,
                   agent=args.agent, purpose=args.purpose, rebuild=args.rebuild,
                   recorded=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                   snapshot=measure(path))
        state.mkdir(mode=0o700, parents=True, exist_ok=True)
        with index.open("a", encoding="utf-8") as stream:
            fcntl.flock(stream, fcntl.LOCK_EX)
            stream.write(json.dumps(row)+"\n")
            stream.flush()
            os.fsync(stream.fileno())
        print(index)
        return
    latest = {}
    if index.exists():
        with index.open(encoding="utf-8") as stream:
            fcntl.flock(stream, fcntl.LOCK_SH)
            for line in stream:
                row = json.loads(line)
                if row["project"] != str(root):
                    parser.error("project mismatch")
                latest[row["path"]] = row
    rows = [report(root, r) for r in latest.values()]
    if args.scan:
        for child in artifact(root, args.scan).iterdir():
            key = str(child.relative_to(root))
            if key not in latest:
                row = report(root, {"path":key, "snapshot":None, "kind":"unindexed"})
                if row["status"]=="changed":
                    row["status"]="unknown ownership"
                rows.append(row)
    rows.sort(key=lambda r: r.get("current",{}).get("bytes",-1),reverse=True)
    if args.json:
        print(json.dumps(dict(project=str(root), index=str(index), entries=rows), indent=2))
    else:
        print(f"{root}  ({len(rows)} entries, nested sizes may overlap)")
        for r in rows:
            cur = r.get("current")
            size = f"{cur['bytes']/2**20:10.1f} MiB" if cur else "           —"
            print(size, r["kind"], r["status"], json.dumps(r["path"]),
                  "tracked", r.get("tracked","?"), "shared files", cur["shared"] if cur else "?")
            if "agent" in r:
                print("  ", r["recorded"], *(json.dumps(r[k]) for k in ("agent","purpose","rebuild")))

if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError) as exc:
        raise SystemExit(str(exc))
