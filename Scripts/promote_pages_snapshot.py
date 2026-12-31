#!/usr/bin/env python3
"""Commit one verified appcast.xml as an isolated fast-forward gh-pages snapshot."""
import argparse, subprocess, sys, tempfile
from pathlib import Path

def run(args, cwd, capture=False):
    proc = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if proc.returncode != 0:
        fail(f"{' '.join(args)} failed: {proc.stderr.strip() or proc.stdout.strip()}")
    return proc.stdout.strip() if capture else ""

def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    raise SystemExit(1)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--repo-dir", type=Path, required=True)
    p.add_argument("--feed", type=Path, required=True)
    p.add_argument("--expected-prior", default="none", help="expected gh-pages SHA or 'none' for first deployment")
    p.add_argument("--message", default="Publish verified appcast snapshot")
    p.add_argument("--push", action="store_true")
    p.add_argument("--github-output")
    args = p.parse_args()
    if not (args.expected_prior == "none" or all(c in "0123456789abcdef" for c in args.expected_prior) and len(args.expected_prior) == 40):
        fail("--expected-prior must be a 40-character SHA or 'none'")
    repo = str(args.repo_dir)
    subprocess.run(
        ["git", "fetch", "--quiet", "origin", "gh-pages"], cwd=repo,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    current_proc = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", "refs/remotes/origin/gh-pages"],
        cwd=repo, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
    )
    current = current_proc.stdout.strip() if current_proc.returncode == 0 else None
    if args.expected_prior == "none":
        if current is not None:
            fail(f"first deployment expected but origin/gh-pages already exists at {current}")
    elif current != args.expected_prior:
        fail(f"gh-pages HEAD changed (expected {args.expected_prior}, found {current or 'none'})")
    feed_bytes = args.feed.read_bytes()
    if not feed_bytes:
        fail("feed snapshot is empty")
    with tempfile.NamedTemporaryFile() as handle:
        handle.write(feed_bytes)
        handle.flush()
        blob = run(["git", "hash-object", "-w", handle.name], repo, capture=True)
    tree_input = f"100644 blob {blob}\tappcast.xml\n"
    tree_proc = subprocess.run(
        ["git", "mktree"], cwd=repo, input=tree_input, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, text=True,
    )
    if tree_proc.returncode != 0:
        fail(f"git mktree failed: {tree_proc.stderr.strip()}")
    tree = tree_proc.stdout.strip()
    commit_cmd = ["git", "commit-tree", tree, "-m", args.message]
    if current:
        commit_cmd += ["-p", current]
    new_commit = run(commit_cmd, repo, capture=True)
    if args.push:
        run(["git", "push", "--quiet", "origin", f"{new_commit}:refs/heads/gh-pages"], repo)
    if args.github_output:
        with open(args.github_output, "a", encoding="utf-8") as handle:
            handle.write(f"snapshot_commit={new_commit}\n")
    print(new_commit)

if __name__ == "__main__":
    main()
