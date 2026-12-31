#!/usr/bin/env python3
"""Generate and cryptographically verify a signed stable Sparkle feed offline."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

SPARKLE_NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"
SPARKLE = f"{{{SPARKLE_NS}}}"
BUNDLE_ID = "com.brandonroehl.Put"
PRODUCTION_FEED = "https://brandonroehl.github.io/Put/appcast.xml"

# --- Minimal RFC 8032 Ed25519 verification (no third-party dependency) ---
_P = 2**255 - 19
_D = (-121665 * pow(121666, _P - 2, _P)) % _P
_I = pow(2, (_P - 1) // 4, _P)
_L = 2**252 + 27742317777372353535851937790883648493


def _inv(x: int) -> int:
    return pow(x, _P - 2, _P)


def _xrecover(y: int) -> int:
    xx = (y * y - 1) * _inv(_D * y * y + 1) % _P
    x = pow(xx, (_P + 3) // 8, _P)
    if (x * x - xx) % _P != 0:
        x = (x * _I) % _P
    if x % 2 != 0:
        x = _P - x
    return x


_BY = 4 * _inv(5) % _P
_B = (_xrecover(_BY), _BY)


def _add(p1, p2):
    x1, y1 = p1
    x2, y2 = p2
    x3 = (x1 * y2 + x2 * y1) * _inv(1 + _D * x1 * x2 * y1 * y2) % _P
    y3 = (y1 * y2 + x1 * x2) * _inv(1 - _D * x1 * x2 * y1 * y2) % _P
    return (x3, y3)


def _mult(point, n: int):
    result = (0, 1)
    while n > 0:
        if n & 1:
            result = _add(result, point)
        point = _add(point, point)
        n >>= 1
    return result


def _decode_point(data: bytes):
    if len(data) != 32:
        raise ValueError("invalid point length")
    y = int.from_bytes(data, "little") & ((1 << 255) - 1)
    x = _xrecover(y)
    if (x & 1) != (data[31] >> 7):
        x = _P - x
    if (-x * x + y * y - 1 - _D * x * x * y * y) % _P != 0:
        raise ValueError("point not on curve")
    return (x, y)


def verify_ed25519(public_key: bytes, message: bytes, signature: bytes) -> bool:
    try:
        if len(public_key) != 32 or len(signature) != 64:
            return False
        r_bytes = signature[:32]
        s = int.from_bytes(signature[32:], "little")
        if s >= _L:
            return False
        r_point = _decode_point(r_bytes)
        public_point = _decode_point(public_key)
        h = int.from_bytes(
            hashlib.sha512(r_bytes + public_key + message).digest(), "little"
        ) % _L
        return _mult(_B, s) == _add(r_point, _mult(public_point, h))
    except ValueError:
        return False


def fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def find_sparkle_bin(explicit: str | None) -> Path:
    if explicit:
        path = Path(explicit)
        if (path / "generate_appcast").is_file() and (path / "sign_update").is_file():
            return path
        fail(f"--sparkle-tools does not contain pinned Sparkle tools: {path}")
    env = os.environ.get("SPARKLE_TOOLS_DIR")
    if env:
        return find_sparkle_bin(env)
    root = Path.home() / "Library/Developer/Xcode/DerivedData"
    matches = sorted(root.glob("Put-*/SourcePackages/artifacts/sparkle/Sparkle/bin"))
    for path in reversed(matches):
        if (path / "generate_appcast").is_file() and (path / "sign_update").is_file():
            return path
    fail("could not locate pinned Sparkle tools; pass --sparkle-tools or set SPARKLE_TOOLS_DIR")


def key_args():
    """Return (arguments, stdin_bytes) without generating or logging private keys."""
    key_file = os.environ.get("SPARKLE_ED_KEY_FILE")
    if key_file:
        if not Path(key_file).is_file():
            fail("SPARKLE_ED_KEY_FILE does not exist")
        return ["--ed-key-file", key_file], None
    key_secret = os.environ.get("SPARKLE_ED_KEY")
    if key_secret:
        return ["--ed-key-file", "-"], key_secret.encode("utf-8")
    return ["--account", os.environ.get("SPARKLE_ED_ACCOUNT", "ed25519")], None


def run_checked(cmd, *, input_data=None, cwd=None, what="command"):
    proc = subprocess.run(
        cmd,
        input=input_data,
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        detail = proc.stderr.decode("utf-8", "replace").strip() or proc.stdout.decode(
            "utf-8", "replace"
        ).strip()
        fail(f"{what} failed: {detail}")
    return proc.stdout.decode("utf-8", "replace")


def validate_tag_and_version(tag: str, version: str, build: str) -> None:
    match = re.fullmatch(r"v(\d+)\.(\d+)\.(\d+)", tag)
    if not match:
        fail(f"tag must be strict stable vMAJOR.MINOR.PATCH (got {tag})")
    if ".".join(match.groups()) != version:
        fail(f"tag {tag} does not match marketing version {version}")
    if not re.fullmatch(r"[1-9][0-9]*", build):
        fail(f"build must be a positive increasing integer (got {build})")


def validate_notes(notes: bytes) -> str:
    text = notes.decode("utf-8")
    if not text.strip():
        fail("release notes Markdown must be nonempty")
    lowered = text.lower()
    if "<script" in lowered or "javascript:" in lowered:
        fail("release notes must not include JavaScript")
    return text


def unpack_and_validate_zip(zip_path: Path, version: str, build: str, temp_dir: Path):
    expected = f"Put-{version}-{build}.zip"
    if zip_path.name != expected:
        fail(f"asset must be immutable full ZIP named {expected} (got {zip_path.name})")
    if ".delta" in zip_path.name.lower():
        fail("delta archives are not allowed")
    extract = temp_dir / "app"
    extract.mkdir()
    run_checked(
        ["ditto", "-x", "-k", str(zip_path), str(extract)],
        what="ZIP extraction",
    )
    entries = list(extract.iterdir())
    if len(entries) != 1 or entries[0].name != "Put.app":
        fail("ZIP must contain only top-level Put.app")
    app = entries[0]
    plist_path = app / "Contents/Info.plist"
    with plist_path.open("rb") as handle:
        info = plistlib.load(handle)
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        fail(f"wrong app bundle identifier: {info.get('CFBundleIdentifier')}")
    if info.get("CFBundleShortVersionString") != version:
        fail("archive marketing version does not match input")
    if str(info.get("CFBundleVersion")) != build:
        fail("archive integer build does not match input")
    min_os = info.get("LSMinimumSystemVersion")
    if not isinstance(min_os, str) or not min_os:
        fail("archive LSMinimumSystemVersion is missing")
    for key in (
        "SUFeedURL",
        "SUPublicEDKey",
        "SUVerifyUpdateBeforeExtraction",
        "SURequireSignedFeed",
        "SURequireFeedBundleIdentifier",
    ):
        if key not in info:
            fail(f"app is missing required Sparkle key {key}")
    if info.get("SUFeedURL") != PRODUCTION_FEED:
        fail("app SUFeedURL is not the verified HTTPS Pages feed")
    if info.get("SUVerifyUpdateBeforeExtraction") is not True:
        fail("SUVerifyUpdateBeforeExtraction must be enabled")
    if info.get("SURequireSignedFeed") is not True:
        fail("SURequireSignedFeed must be enabled")
    if info.get("SURequireFeedBundleIdentifier") is not True:
        fail("SURequireFeedBundleIdentifier must be enabled")
    if info.get("SUEnableJavaScript") is True:
        fail("SUEnableJavaScript must remain disabled")
    try:
        public_key = base64.b64decode(info["SUPublicEDKey"], validate=True)
    except Exception:
        fail("app SUPublicEDKey is not valid base64")
    if len(public_key) != 32:
        fail("app SUPublicEDKey must decode to 32 bytes")
    return app, info, public_key, min_os


def validate_existing_feed(feed_bytes: bytes):
    try:
        root = ET.fromstring(feed_bytes)
    except ET.ParseError as error:
        fail(f"existing appcast is malformed XML: {error}")
    if root.tag != "rss":
        fail("appcast root must be rss")
    channel = root.find("channel")
    if channel is None:
        fail("appcast missing channel")
    bundle = channel.find(f"{SPARKLE}bundleIdentifier")
    if bundle is not None and (bundle.text or "").strip() != BUNDLE_ID:
        fail("existing appcast bundle identifier mismatch")
    old_items = []
    seen_builds = set()
    for item in channel.findall("item"):
        version = item.findtext(f"{SPARKLE}version")
        display = item.findtext(f"{SPARKLE}shortVersionString")
        enclosure = item.find("enclosure")
        if not version or not display or enclosure is None:
            fail("existing appcast item missing version or enclosure")
        if item.find(f"{SPARKLE}deltaFrom") is not None or enclosure.get(f"{SPARKLE}deltaFrom"):
            fail("existing appcast contains forbidden delta update")
        if (item.findtext(f"{SPARKLE}channel") or "").strip():
            fail("beta/custom channels are out of scope")
        url = enclosure.get("url", "")
        if not url.startswith("https://"):
            fail(f"existing appcast contains insecure enclosure URL: {url}")
        if not re.fullmatch(r"[1-9][0-9]*", version):
            fail(f"existing build is not a positive integer: {version}")
        build_num = int(version)
        if build_num in seen_builds:
            fail(f"existing appcast has duplicate build {build_num}")
        seen_builds.add(build_num)
        old_items.append((build_num, display, url))
    return old_items, seen_builds


def extract_new_item(generated_xml: str) -> str:
    match = re.search(r"<item>.*?</item>", generated_xml, re.DOTALL)
    if not match:
        fail("generate_appcast did not produce an item")
    return match.group(0)


def parse_item_fields(item_xml: str):
    root = ET.fromstring(
        f'<rss xmlns:sparkle="{SPARKLE_NS}">{item_xml}</rss>'
    ).find("item")
    enclosure = root.find("enclosure")
    return {
        "version": root.findtext(f"{SPARKLE}version"),
        "display": root.findtext(f"{SPARKLE}shortVersionString"),
        "min_os": root.findtext(f"{SPARKLE}minimumSystemVersion"),
        "description": root.findtext("description"),
        "url": enclosure.get("url") if enclosure is not None else None,
        "length": enclosure.get("length") if enclosure is not None else None,
        "signature": enclosure.get(f"{SPARKLE}edSignature") if enclosure is not None else None,
        "type": enclosure.get("type") if enclosure is not None else None,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True, help="stable tag, e.g. v1.3.0")
    parser.add_argument("--version", required=True, help="marketing version, e.g. 1.3.0")
    parser.add_argument("--build", required=True, help="increasing integer build")
    parser.add_argument("--zip", required=True, type=Path, help="final Put-<version>-<build>.zip")
    parser.add_argument("--notes", required=True, type=Path, help="versioned Markdown notes")
    parser.add_argument("--output", required=True, type=Path, help="signed appcast output path")
    parser.add_argument("--existing-feed", type=Path, help="previous published appcast history")
    parser.add_argument("--high-water-file", type=Path, help="JSON high-water/withdrawn history")
    parser.add_argument("--withdrawn-builds", default="", help="comma-separated withdrawn builds")
    parser.add_argument("--sparkle-tools", help="pinned Sparkle bin directory")
    parser.add_argument("--link", default="https://github.com/BrandonRoehl/Put")
    args = parser.parse_args()

    tools = find_sparkle_bin(args.sparkle_tools)
    validate_tag_and_version(args.tag, args.version, args.build)
    build_num = int(args.build)
    if not args.zip.is_file():
        fail(f"missing archive: {args.zip}")
    if not args.notes.is_file():
        fail(f"missing release notes: {args.notes}")
    if args.notes.stem != args.zip.stem:
        fail("release notes Markdown filename must match the archive basename")
    notes_text = validate_notes(args.notes.read_bytes())

    high_water = {"highest_build": 0, "withdrawn_builds": []}
    if args.high_water_file and args.high_water_file.exists():
        try:
            loaded = json.loads(args.high_water_file.read_text())
            high_water["highest_build"] = int(loaded.get("highest_build", 0))
            high_water["withdrawn_builds"] = sorted({int(x) for x in loaded.get("withdrawn_builds", [])})
        except Exception as error:
            fail(f"invalid high-water history JSON: {error}")
    withdrawn = set(high_water["withdrawn_builds"])
    for raw in args.withdrawn_builds.split(","):
        if raw.strip():
            if not re.fullmatch(r"[1-9][0-9]*", raw.strip()):
                fail(f"invalid withdrawn build: {raw}")
            withdrawn.add(int(raw.strip()))
    if build_num in withdrawn:
        fail(f"build {build_num} was withdrawn and cannot be reused")

    existing_bytes = b""
    old_items = []
    existing_builds = set()
    if args.existing_feed and args.existing_feed.exists():
        existing_bytes = args.existing_feed.read_bytes()
        old_items, existing_builds = validate_existing_feed(existing_bytes)
    if build_num <= max(existing_builds | {high_water["highest_build"]}, default=0):
        fail("build must be a new, increasing integer build")
    if any(build_num == old_build for old_build, _, _ in old_items):
        fail("build already exists in published feed history")

    expected_url = (
        f"https://github.com/BrandonRoehl/Put/releases/download/{args.tag}/{args.zip.name}"
    )
    with tempfile.TemporaryDirectory(prefix="put-appcast.") as temp:
        temp_path = Path(temp)
        app, info, public_key, min_os = unpack_and_validate_zip(
            args.zip, args.version, args.build, temp_path
        )
        staging = temp_path / "staging"
        staging.mkdir()
        shutil.copy2(args.zip, staging / args.zip.name)
        shutil.copy2(args.notes, staging / f"{args.zip.stem}.md")
        key_arguments, key_stdin = key_args()
        generated_path = temp_path / "generated.xml"
        run_checked(
            [
                str(tools / "generate_appcast"),
                *key_arguments,
                "--embed-release-notes",
                "--disable-signing-warning",
                "--maximum-versions",
                "0",
                "--maximum-deltas",
                "0",
                "--download-url-prefix",
                expected_url.rsplit("/", 1)[0] + "/",
                "--link",
                args.link,
                "-o",
                str(generated_path),
                str(staging),
            ],
            input_data=key_stdin,
            what="generate_appcast",
        )
        generated_xml = generated_path.read_text()
        if "<delta" in generated_xml.lower():
            fail("generated appcast unexpectedly contains delta updates")
        generated_item_xml = extract_new_item(generated_xml)
        fields = parse_item_fields(generated_item_xml)
        if fields["version"] != args.build:
            fail("generated item build mismatch")
        if fields["display"] != args.version:
            fail("generated item display version mismatch")
        if fields["min_os"] != min_os:
            fail("generated item minimum OS does not match archived app")
        if fields["url"] != expected_url:
            fail("generated item enclosure URL is not the immutable GitHub Release URL")
        if fields["length"] != str(args.zip.stat().st_size):
            fail("generated item enclosure length mismatch")
        if fields["type"] != "application/octet-stream":
            fail("generated enclosure is not a full archive")
        if not fields["signature"]:
            fail("generated item has no EdDSA signature")
        zip_bytes = args.zip.read_bytes()
        if not verify_ed25519(
            public_key, zip_bytes, base64.b64decode(fields["signature"], validate=True)
        ):
            fail("enclosure EdDSA signature does not verify with embedded SUPublicEDKey")
        if notes_text.strip() not in (fields["description"] or ""):
            fail("embedded release notes do not match reviewed Markdown")
        if notes_text.strip() not in fields["description"].strip():
            fail("embedded release notes were transformed")

        # Merge into history while preserving old item blocks and URLs byte-for-byte.
        if existing_bytes:
            feed_text = existing_bytes.decode("utf-8")
            signature_marker = "<!-- sparkle-signatures:"
            marker_index = feed_text.rfind(signature_marker)
            if marker_index != -1:
                feed_text = feed_text[:marker_index]
        else:
            feed_text = generated_xml
            feed_text = re.sub(r"<!-- sparkle-signatures:.*?-->\s*$", "", feed_text, flags=re.DOTALL)
        # Ensure feed bundle identifier is present.
        if f"<sparkle:bundleIdentifier>{BUNDLE_ID}</sparkle:bundleIdentifier>" not in feed_text:
            channel_match = re.search(r"<channel[^>]*>", feed_text)
            if not channel_match:
                fail("cannot locate channel in appcast")
            insertion = f"\n        <sparkle:bundleIdentifier>{BUNDLE_ID}</sparkle:bundleIdentifier>"
            feed_text = (
                feed_text[: channel_match.end()]
                + insertion
                + feed_text[channel_match.end() :]
            )
        if existing_bytes:
            # Insert new item before the first existing item (or before </channel>).
            item_match = re.search(r"\n([ \t]*)<item>", feed_text)
            item_block = "        " + generated_item_xml
            if item_match:
                feed_text = (
                    feed_text[: item_match.start()]
                    + "\n"
                    + item_block
                    + feed_text[item_match.start() :]
                )
            else:
                close_index = feed_text.rfind("</channel>")
                if close_index == -1:
                    fail("cannot locate closing channel tag")
                feed_text = (
                    feed_text[:close_index]
                    + item_block
                    + "\n    "
                    + feed_text[close_index:]
                )
        unsigned_path = temp_path / "appcast-unsigned.xml"
        unsigned_path.write_text(feed_text, encoding="utf-8")
        try:
            ET.fromstring(feed_text)
        except ET.ParseError as error:
            fail(f"merged appcast is malformed XML: {error}")

        signed_path = temp_path / "appcast-signed.xml"
        shutil.copy2(unsigned_path, signed_path)
        run_checked(
            [
                str(tools / "sign_update"),
                *key_arguments,
                "--disable-signing-warning",
                str(signed_path),
            ],
            input_data=key_stdin,
            what="sign_update appcast",
        )
        signed_bytes = signed_path.read_bytes()
        signed_text = signed_bytes.decode("utf-8")
        if "<script" in signed_text.lower() or "javascript:" in signed_text.lower():
            fail("signed appcast must not contain JavaScript")
        if re.search(r"<[^>]*delta", signed_text, re.IGNORECASE):
            fail("signed appcast contains forbidden delta update")
        if any(url.startswith("http://") for url in re.findall(r'url="([^"]+)"', signed_text)):
            fail("signed appcast contains insecure URL")
        # Validate feed signature against embedded public key.
        marker = "<!-- sparkle-signatures:\n"
        marker_index = signed_text.rfind(marker)
        if marker_index == -1:
            fail("signed appcast missing Sparkle signature block")
        content_bytes = signed_bytes[:marker_index]
        block = signed_text[marker_index + len(marker) :]
        match = re.search(r"edSignature:\s*(\S+)", block)
        length_match = re.search(r"length:\s*(\d+)", block)
        if not match or not length_match:
            fail("signed appcast signature block is incomplete")
        if int(length_match.group(1)) != len(content_bytes):
            fail("signed appcast content length mismatch")
        if not verify_ed25519(
            public_key, content_bytes, base64.b64decode(match.group(1), validate=True)
        ):
            fail("appcast EdDSA signature does not verify with embedded SUPublicEDKey")

        # Verify existing entries and URLs are preserved and new item exists.
        final_items, final_builds = validate_existing_feed(content_bytes)
        if build_num not in final_builds:
            fail("signed appcast does not contain new build")
        final_by_build = {b: (d, u) for b, d, u in final_items}
        for old_build, old_display, old_url in old_items:
            if final_by_build.get(old_build) != (old_display, old_url):
                fail("existing appcast item or URL was rewritten")
        if final_by_build.get(build_num) != (args.version, expected_url):
            fail("new appcast item URL/version mismatch")
        if info.get("SUEnableJavaScript") is True:
            fail("JavaScript must remain disabled")
        if args.output.exists() and args.output.resolve() == args.existing_feed.resolve():
            pass

        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(signed_bytes)

    if args.high_water_file:
        high_water["highest_build"] = max(
            high_water["highest_build"], build_num, max(existing_builds, default=0)
        )
        high_water["withdrawn_builds"] = sorted(withdrawn)
        args.high_water_file.parent.mkdir(parents=True, exist_ok=True)
        args.high_water_file.write_text(
            json.dumps(high_water, indent=2, sort_keys=True) + "\n"
        )
    print(f"Wrote verified signed appcast {args.output} for {args.tag} build {args.build}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
