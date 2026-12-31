#!/usr/bin/env python3
"""Verify a Pages snapshot directory contains only safe public feed resources."""
import argparse, hashlib, os, sys, xml.etree.ElementTree as ET
from pathlib import Path

ALLOWED = {"appcast.xml", "index.html"}

def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    raise SystemExit(1)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("directory", type=Path)
    p.add_argument("--expected-sha256")
    p.add_argument("--require-appcast", action="store_true")
    p.add_argument("--github-output")
    args = p.parse_args()
    root = args.directory
    if not root.is_dir():
        fail(f"snapshot directory missing: {root}")
    entries = []
    for entry in root.iterdir():
        if entry.name not in ALLOWED:
            fail(f"unexpected public snapshot entry: {entry.name}")
        if not entry.is_file() or entry.is_symlink():
            fail(f"snapshot entries must be regular files: {entry.name}")
        entries.append(entry)
    feed = root / "appcast.xml"
    if args.require_appcast and not feed.is_file():
        fail("appcast.xml is required")
    if feed.is_file():
        data = feed.read_bytes()
        try:
            ET.fromstring(data)
        except ET.ParseError as error:
            fail(f"malformed appcast.xml: {error}")
        text = data.decode("utf-8", errors="strict")
        if "<script" in text.lower() or "javascript:" in text.lower():
            fail("appcast must not contain JavaScript")
        if "<!-- sparkle-signatures:" not in text:
            fail("production appcast snapshot must be signed")
        if 'url="http://' in text:
            fail("appcast contains insecure URL")
        digest = hashlib.sha256(data).hexdigest()
        if args.expected_sha256 and digest != args.expected_sha256:
            fail("snapshot appcast SHA-256 does not match expected hash")
    else:
        digest = ""
    index = root / "index.html"
    if index.is_file():
        html = index.read_text(encoding="utf-8")
        if "<script" in html.lower() or "javascript:" in html.lower():
            fail("bootstrap index.html must not contain JavaScript")
    if args.github_output:
        with open(args.github_output, "a", encoding="utf-8") as handle:
            handle.write(f"feed_sha256={digest}\n")
    print(f"Verified public Pages snapshot ({len(entries)} file(s), appcast SHA-256 {digest or 'none'})")

if __name__ == "__main__":
    main()
