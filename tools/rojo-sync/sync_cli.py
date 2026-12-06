#!/usr/bin/env python3
"""Rojo & Git Sync CLI — Terminal & AI-agent friendly sync tool for Roblox Rojo projects.

Usage:
    python sync_cli.py status [--json]
    python sync_cli.py connect <github_url> [--name <name>] [--email <email>] [--json]
    python sync_cli.py sync [-m "Commit message"] [--pull-only | --push-only] [--json]
    python sync_cli.py branch list [--json]
    python sync_cli.py branch new <branch_name> [--json]
    python sync_cli.py branch switch <branch_name> [--json]
    python sync_cli.py branch merge <branch_name> [--json]
    python sync_cli.py syncback --input <file.rbxl> [--dry-run] [--json]
    python sync_cli.py serve [--port 34872]
    python sync_cli.py build [-o build.rbxl] [--json]
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

def _detect_project_dir() -> Path:
    base = (
        Path(sys.executable).resolve().parent
        if getattr(sys, "frozen", False)
        else Path(__file__).resolve().parent
    )
    cur = base
    for _ in range(4):
        if (cur / "default.project.json").exists() or (cur / ".git").exists():
            return cur
        if cur.parent == cur:
            break
        cur = cur.parent
    return base


PROJECT_DIR = _detect_project_dir()
CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)

DEFAULT_GITIGNORE = (
    "*.rbxl\n"
    "*.rbxlx\n"
    "/*.rbxl.lock\n"
    "/*.rbxlx.lock\n"
    "sourcemap.json\n"
    "__pycache__/\n"
    "build/\n"
    "dist/\n"
    "*.spec\n"
    "*.exe\n"
)


def run_cmd(cmd: list[str], cwd: Path = PROJECT_DIR) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            cwd=cwd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            creationflags=CREATE_NO_WINDOW,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except FileNotFoundError:
        return 127, "", f"Command not found: {cmd[0]}"


def normalize_github_url(raw: str) -> str:
    url = raw.strip()
    if url.startswith("github.com/"):
        url = "https://" + url
    if url.startswith("https://github.com/") and not url.endswith(".git"):
        url = url.rstrip("/") + ".git"
    return url


def emit(data: dict[str, Any], as_json: bool) -> int:
    if as_json:
        print(json.dumps(data, indent=2, ensure_ascii=False))
    else:
        ok = data.get("ok", True)
        prefix = "[OK]" if ok else "[ERROR]"
        if "message" in data:
            print(f"{prefix} {data['message']}")
        for key, val in data.items():
            if key in ("ok", "message", "logs"):
                continue
            if isinstance(val, list):
                print(f"  {key}: {', '.join(str(x) for x in val) if val else '(none)'}")
            else:
                print(f"  {key}: {val}")
        for log_line in data.get("logs", []):
            print(f"  | {log_line}")
    return 0 if data.get("ok", True) else 1


def get_status_dict() -> dict[str, Any]:
    is_repo = (PROJECT_DIR / ".git").exists()
    info: dict[str, Any] = {
        "ok": True,
        "project_dir": str(PROJECT_DIR),
        "has_default_project": (PROJECT_DIR / "default.project.json").exists(),
        "has_git": shutil.which("git") is not None,
        "has_rojo": shutil.which("rojo") is not None,
        "is_git_repo": is_repo,
        "branch": None,
        "remote_origin": None,
        "dirty_files": [],
        "branches": [],
    }
    if not is_repo:
        return info

    b_code, branch, _ = run_cmd(["git", "rev-parse", "--abbrev-ref", "HEAD"])
    info["branch"] = branch if b_code == 0 and branch != "HEAD" else "(no commits yet)"

    r_code, remote_url, _ = run_cmd(["git", "remote", "get-url", "origin"])
    info["remote_origin"] = remote_url if r_code == 0 and remote_url else None

    _, status_out, _ = run_cmd(["git", "status", "--porcelain"])
    info["dirty_files"] = [line.strip() for line in status_out.splitlines() if line.strip()]

    _, br_out, _ = run_cmd(["git", "branch", "--format=%(refname:short)"])
    info["branches"] = [b.strip() for b in br_out.splitlines() if b.strip()]
    return info


def ensure_identity(name: str | None, email: str | None, logs: list[str]) -> bool:
    if name:
        run_cmd(["git", "config", "user.name", name])
        logs.append(f"git user.name set to {name}")
    if email:
        run_cmd(["git", "config", "user.email", email])
        logs.append(f"git user.email set to {email}")

    n_code, cur_name, _ = run_cmd(["git", "config", "user.name"])
    e_code, cur_email, _ = run_cmd(["git", "config", "user.email"])
    return bool(n_code == 0 and cur_name and e_code == 0 and cur_email)


def cmd_status(args: argparse.Namespace) -> int:
    data = get_status_dict()
    data["message"] = "Project sync status"
    return emit(data, args.json)


def cmd_connect(args: argparse.Namespace) -> int:
    url = normalize_github_url(args.url)
    logs: list[str] = []

    if not (PROJECT_DIR / ".git").exists():
        code, out, err = run_cmd(["git", "init", "-b", "main"])
        if code != 0:
            code, out, err = run_cmd(["git", "init"])
        if out or err:
            logs.append(out or err)
        if code != 0:
            return emit({"ok": False, "message": "Failed to initialize git repo", "logs": logs}, args.json)

    gitignore = PROJECT_DIR / ".gitignore"
    if not gitignore.exists():
        gitignore.write_text(DEFAULT_GITIGNORE, encoding="utf-8")
        logs.append("Created default .gitignore")

    if not ensure_identity(args.name, args.email, logs):
        return emit(
            {
                "ok": False,
                "message": "Git user.name/user.email not set. Pass --name and --email.",
                "logs": logs,
            },
            args.json,
        )

    r_code, _, _ = run_cmd(["git", "remote", "get-url", "origin"])
    if r_code == 0:
        code, out, err = run_cmd(["git", "remote", "set-url", "origin", url])
    else:
        code, out, err = run_cmd(["git", "remote", "add", "origin", url])
    if code != 0:
        return emit({"ok": False, "message": f"Failed to set remote origin: {err or out}", "logs": logs}, args.json)
    logs.append(f"origin -> {url}")

    f_code, f_out, f_err = run_cmd(["git", "fetch", "origin"])
    if f_out or f_err:
        logs.append(f_out or f_err)
    if f_code != 0:
        return emit(
            {"ok": False, "message": "Failed to fetch origin. Verify URL and GitHub auth.", "logs": logs},
            args.json,
        )

    _, remote_heads, _ = run_cmd(["git", "ls-remote", "--heads", "origin"])
    has_remote_commits = bool(remote_heads.strip())
    local_has_commit = run_cmd(["git", "rev-parse", "--verify", "HEAD"])[0] == 0

    if not has_remote_commits:
        run_cmd(["git", "branch", "-M", "main"])
        run_cmd(["git", "add", "-A"])
        _, st, _ = run_cmd(["git", "status", "--porcelain"])
        if st:
            c_code, c_out, c_err = run_cmd(["git", "commit", "-m", "Initial commit"])
            logs.append(c_out or c_err)
            if c_code != 0:
                return emit({"ok": False, "message": "Initial commit failed", "logs": logs}, args.json)
        p_code, p_out, p_err = run_cmd(["git", "push", "-u", "origin", "main"])
        logs.append(p_out or p_err)
        return emit(
            {
                "ok": p_code == 0,
                "message": "Uploaded initial project to GitHub (main)" if p_code == 0 else "Push failed",
                "remote_origin": url,
                "branch": "main",
                "logs": logs,
            },
            args.json,
        )

    remote_branch = "main"
    for line in remote_heads.splitlines():
        if "refs/heads/main" in line:
            remote_branch = "main"
            break
        if "refs/heads/master" in line:
            remote_branch = "master"
    else:
        remote_branch = remote_heads.splitlines()[0].split()[-1].replace("refs/heads/", "")

    if not local_has_commit:
        co_code, co_out, co_err = run_cmd(["git", "checkout", "-B", remote_branch, f"origin/{remote_branch}"])
        logs.append(co_out or co_err)
        return emit(
            {
                "ok": co_code == 0,
                "message": f"Downloaded repo from origin/{remote_branch}" if co_code == 0 else "Checkout failed",
                "remote_origin": url,
                "branch": remote_branch,
                "logs": logs,
            },
            args.json,
        )

    pl_code, pl_out, pl_err = run_cmd(
        ["git", "pull", "--rebase", "origin", remote_branch, "--allow-unrelated-histories"]
    )
    logs.append(pl_out or pl_err)
    return emit(
        {
            "ok": pl_code == 0,
            "message": f"Connected and synced with origin/{remote_branch}" if pl_code == 0 else "Pull rebase failed",
            "remote_origin": url,
            "branch": remote_branch,
            "logs": logs,
        },
        args.json,
    )


def cmd_sync(args: argparse.Namespace) -> int:
    logs: list[str] = []
    r_code, remote_url, _ = run_cmd(["git", "remote", "get-url", "origin"])
    if r_code != 0 or not remote_url:
        return emit({"ok": False, "message": "Remote 'origin' not configured. Run 'connect <url>' first."}, args.json)

    b_code, branch, _ = run_cmd(["git", "rev-parse", "--abbrev-ref", "HEAD"])
    if b_code != 0 or not branch or branch == "HEAD":
        return emit({"ok": False, "message": "No active branch found. Run 'connect <url>' first."}, args.json)

    if args.pull_only:
        code, out, err = run_cmd(["git", "pull", "--rebase", "origin", branch])
        if out or err:
            logs.append(out or err)
        return emit(
            {"ok": code == 0, "message": f"Pulled origin/{branch}" if code == 0 else "Pull failed", "logs": logs},
            args.json,
        )

    if not ensure_identity(None, None, logs):
        return emit({"ok": False, "message": "Git user.name/user.email not configured."}, args.json)

    run_cmd(["git", "add", "-A"])
    _, st, _ = run_cmd(["git", "status", "--porcelain"])
    if st:
        c_code, c_out, c_err = run_cmd(["git", "commit", "-m", args.message])
        if c_out or c_err:
            logs.append(c_out or c_err)
        if c_code != 0:
            return emit({"ok": False, "message": "Commit failed", "logs": logs}, args.json)
    else:
        logs.append("No local changes to commit.")

    if not args.push_only:
        pl_code, pl_out, pl_err = run_cmd(["git", "pull", "--rebase", "origin", branch])
        if pl_out or pl_err:
            logs.append(pl_out or pl_err)
        if pl_code != 0:
            return emit({"ok": False, "message": "Pull rebase failed (possible merge conflict)", "logs": logs}, args.json)

    p_code, p_out, p_err = run_cmd(["git", "push", "-u", "origin", branch])
    if p_out or p_err:
        logs.append(p_out or p_err)
    return emit(
        {
            "ok": p_code == 0,
            "message": f"Synced branch '{branch}' with origin" if p_code == 0 else "Push failed",
            "branch": branch,
            "logs": logs,
        },
        args.json,
    )


def cmd_branch(args: argparse.Namespace) -> int:
    action = args.branch_action
    if action == "list":
        _, cur, _ = run_cmd(["git", "rev-parse", "--abbrev-ref", "HEAD"])
        _, br_out, _ = run_cmd(["git", "branch", "--format=%(refname:short)"])
        branches = [b.strip() for b in br_out.splitlines() if b.strip()]
        return emit({"ok": True, "message": "Local branches", "current": cur, "branches": branches}, args.json)

    target = args.name.strip().replace(" ", "-")
    if action == "new":
        code, out, err = run_cmd(["git", "checkout", "-b", target])
        return emit(
            {"ok": code == 0, "message": f"Created and switched to '{target}'" if code == 0 else (err or out)},
            args.json,
        )
    if action == "switch":
        code, out, err = run_cmd(["git", "checkout", target])
        return emit(
            {"ok": code == 0, "message": f"Switched to '{target}'" if code == 0 else (err or out)},
            args.json,
        )
    if action == "merge":
        code, out, err = run_cmd(["git", "merge", target])
        combined = "\n".join(x for x in (out, err) if x)
        conflict = "CONFLICT" in combined.upper()
        return emit(
            {
                "ok": code == 0,
                "conflict": conflict,
                "message": f"Merged '{target}'" if code == 0 else ("Merge conflict detected" if conflict else "Merge failed"),
                "logs": combined.splitlines() if combined else [],
            },
            args.json,
        )
    return 1


def cmd_syncback(args: argparse.Namespace) -> int:
    rbxl = Path(args.input).resolve()
    if not rbxl.exists():
        return emit({"ok": False, "message": f"File not found: {rbxl}"}, args.json)
    cmd = ["rojo", "syncback", "--input", str(rbxl), "default.project.json"]
    if args.dry_run:
        cmd.insert(2, "--dry-run")
        cmd.insert(3, "--list")
    else:
        cmd.insert(2, "--non-interactive")
    code, out, err = run_cmd(cmd)
    logs = [line for line in (out + "\n" + err).splitlines() if line.strip()]
    return emit(
        {
            "ok": code == 0,
            "dry_run": args.dry_run,
            "input": str(rbxl),
            "message": "Syncback completed" if code == 0 else "Syncback failed",
            "logs": logs,
        },
        args.json,
    )


def cmd_build(args: argparse.Namespace) -> int:
    code, out, err = run_cmd(["rojo", "build", "-o", args.output])
    logs = [line for line in (out + "\n" + err).splitlines() if line.strip()]
    return emit(
        {
            "ok": code == 0,
            "output": args.output,
            "message": f"Built {args.output}" if code == 0 else "Build failed",
            "logs": logs,
        },
        args.json,
    )


def cmd_serve(args: argparse.Namespace) -> int:
    if not (PROJECT_DIR / "default.project.json").exists():
        print("[ERROR] default.project.json not found in", PROJECT_DIR, file=sys.stderr)
        return 1
    cmd = ["rojo", "serve", "--port", str(args.port)]
    print(f"[INFO] Running: {' '.join(cmd)} (Ctrl+C to stop)")
    try:
        return subprocess.call(cmd, cwd=PROJECT_DIR)
    except KeyboardInterrupt:
        print("\n[INFO] Rojo server stopped.")
        return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="rojo-sync",
        description="Terminal CLI for syncing Roblox Rojo projects and 2-developer Git workflows.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_status = sub.add_parser("status", help="Show Git, Rojo, and project status")
    p_status.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p_status.set_defaults(func=cmd_status)

    p_connect = sub.add_parser("connect", help="Auto-connect to GitHub repo (init, remote, initial push or download)")
    p_connect.add_argument("url", help="GitHub repository URL")
    p_connect.add_argument("--name", help="Git user.name (if not yet configured)")
    p_connect.add_argument("--email", help="Git user.email (if not yet configured)")
    p_connect.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p_connect.set_defaults(func=cmd_connect)

    p_sync = sub.add_parser("sync", help="Commit local changes, pull --rebase, and push to GitHub")
    p_sync.add_argument("-m", "--message", default="Sync update", help="Commit message")
    mode = p_sync.add_mutually_exclusive_group()
    mode.add_argument("--pull-only", action="store_true", help="Only pull latest changes from origin")
    mode.add_argument("--push-only", action="store_true", help="Commit and push without pulling first")
    p_sync.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p_sync.set_defaults(func=cmd_sync)

    p_branch = sub.add_parser("branch", help="Manage Git branches (list, new, switch, merge)")
    bsub = p_branch.add_subparsers(dest="branch_action", required=True)
    b_list = bsub.add_parser("list", help="List local branches")
    b_list.add_argument("--json", action="store_true")
    for act in ("new", "switch", "merge"):
        bp = bsub.add_parser(act, help=f"{act.capitalize()} a branch")
        bp.add_argument("name", help="Branch name")
        bp.add_argument("--json", action="store_true")
    p_branch.set_defaults(func=cmd_branch)

    p_sb = sub.add_parser("syncback", help="Pull scripts from a Roblox Studio .rbxl file into src/")
    p_sb.add_argument("-i", "--input", required=True, help="Path to .rbxl or .rbxlx file")
    p_sb.add_argument("--dry-run", action="store_true", help="Preview changes without writing")
    p_sb.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p_sb.set_defaults(func=cmd_syncback)

    p_build = sub.add_parser("build", help="Build a .rbxl place file via Rojo")
    p_build.add_argument("-o", "--output", default="build.rbxl", help="Output file path")
    p_build.add_argument("--json", action="store_true", help="Output machine-readable JSON")
    p_build.set_defaults(func=cmd_build)

    p_serve = sub.add_parser("serve", help="Start Rojo live-sync server (blocks until Ctrl+C)")
    p_serve.add_argument("--port", type=int, default=34872, help="Rojo serve port (default 34872)")
    p_serve.set_defaults(func=cmd_serve)

    return parser


def main() -> int:
    os.chdir(PROJECT_DIR)
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
