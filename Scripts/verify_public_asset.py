#!/usr/bin/env python3
"""Verify a publicly downloaded ZIP matches signed feed metadata and embedded public key."""
import argparse, base64, hashlib, re, sys, xml.etree.ElementTree as ET
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate_signed_appcast as appcast

SPARKLE = appcast.SPARKLE

def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    raise SystemExit(1)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--appcast", required=True, type=Path)
    p.add_argument("--zip", required=True, type=Path)
    p.add_argument("--build", required=True)
    p.add_argument("--public-key", required=True)
    args = p.parse_args()
    try:
        public_key = base64.b64decode(args.public_key, validate=True)
    except Exception:
        fail("invalid public key base64")
    data = args.appcast.read_bytes()
    text = data.decode("utf-8")
    marker = "<!-- sparkle-signatures:\n"
    idx = text.rfind(marker)
    if idx == -1:
        fail("feed is not signed")
    content = data[:idx]
    # Verify feed signature if present.
    import re
    sig_match = re.search(r"edSignature:\s*(\S+)", text[idx:])
    length_match = re.search(r"length:\s*(\d+)", text[idx:])
    if not sig_match or not length_match or int(length_match.group(1)) != len(content):
        fail("invalid feed signature block")
    if not appcast.verify_ed25519(public_key, content, base64.b64decode(sig_match.group(1), validate=True)):
        fail("feed signature does not verify with embedded public key")
    root = ET.fromstring(content)
    channel = root.find("channel")
    bundle = channel.findtext(f"{SPARKLE}bundleIdentifier")
    if bundle != appcast.BUNDLE_ID:
        fail("feed bundle identifier mismatch")
    matching = None
    for item in channel.findall("item"):
        if item.findtext(f"{SPARKLE}version") == args.build:
            matching = item
            break
    if matching is None:
        fail("build missing from feed")
    enclosure = matching.find("enclosure")
    if enclosure is None:
        fail("missing enclosure")
    zip_bytes = args.zip.read_bytes()
    if enclosure.get("length") != str(len(zip_bytes)):
        fail("ZIP byte length mismatch")
    signature = enclosure.get(f"{SPARKLE}edSignature")
    if not signature or not appcast.verify_ed25519(public_key, zip_bytes, base64.b64decode(signature, validate=True)):
        fail("ZIP signature does not verify")
    url = enclosure.get("url", "")
    if not url.startswith("https://"):
        fail("enclosure URL is not HTTPS")
    print(f"Public asset verified: {args.zip.name} ({len(zip_bytes)} bytes, SHA-256 {hashlib.sha256(zip_bytes).hexdigest()})")

if __name__ == "__main__":
    main()
