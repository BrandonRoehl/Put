#!/bin/sh
# Creates an isolated orphan gh-pages branch containing only a harmless bootstrap page.
# Never copies the source tree and never advertises a fictitious release.
set -eu
if [ "${1:-}" != "--confirm" ]; then
    echo "usage: $0 --confirm (run from a clean checkout; creates an orphan gh-pages branch, does not push)" >&2
    exit 2
fi
if [ -n "$(git status --porcelain)" ]; then
    echo "error: clean working tree required" >&2
    exit 1
fi
git checkout --orphan gh-pages
git rm -rf --cached . >/dev/null 2>&1 || true
find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
cat > index.html <<'HTML'
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Put Direct releases</title></head>
<body>
<h1>Put Direct releases</h1>
<p>Signed Direct builds are published on the <a href="https://github.com/BrandonRoehl/Put/releases">Put GitHub Releases</a> page. The signed update feed is added after the first verified release.</p>
</body>
</html>
HTML
git add index.html
git commit -m "Bootstrap isolated gh-pages feed branch"
echo "Created isolated gh-pages branch with only index.html. Push explicitly, configure Pages for GitHub Actions, and verify the actual HTTPS project URL before embedding it."
