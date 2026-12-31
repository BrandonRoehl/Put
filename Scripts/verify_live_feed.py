#!/usr/bin/env python3
"""Verify live HTTPS feed bytes match the deployed snapshot with bounded CDN retries."""
import argparse, hashlib, os, sys, time, urllib.request

def fail(msg):
    print(f"error: {msg}", file=sys.stderr)
    raise SystemExit(1)

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--url", required=True)
    p.add_argument("--expected", required=True)
    args = p.parse_args()
    if not args.url.startswith("https://"):
        fail("live verification URL must be HTTPS")
    with open(args.expected, "rb") as handle:
        expected = handle.read()
    expected_sha = hashlib.sha256(expected).hexdigest()
    attempts = int(os.environ.get("PUT_PAGES_RETRY_ATTEMPTS", "6"))
    delays = [1, 2, 4, 8, 16, 30]
    last_error = ""
    for attempt in range(1, attempts + 1):
        try:
            request = urllib.request.Request(
                args.url + f"?verify={expected_sha[:12]}",
                headers={"Cache-Control": "no-cache"},
            )
            with urllib.request.urlopen(request, timeout=20) as response:
                if response.status != 200:
                    last_error = f"HTTP {response.status}"
                else:
                    body = response.read()
                    if body == expected:
                        print(f"Live feed verified: {args.url} ({len(body)} bytes, SHA-256 {expected_sha})")
                        return 0
                    last_error = f"byte mismatch (got {len(body)} bytes SHA-256 {hashlib.sha256(body).hexdigest()})"
        except Exception as error:
            last_error = str(error)
        if attempt < attempts:
            delay = delays[min(attempt - 1, len(delays) - 1)]
            print(f"live feed check attempt {attempt}/{attempts} failed: {last_error}; retrying in {delay}s", file=sys.stderr)
            time.sleep(delay)
    fail(f"live feed verification failed after {attempts} attempts: {last_error}")
    return 1

if __name__ == "__main__":
    raise SystemExit(main())
