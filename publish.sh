#!/usr/bin/env bash
# publish.sh - publish the SleepDeez dashboard to GitHub Pages (c0d3b4t/sleepdeez-tracker, main, root).
# Copies /workspace/sleepdeez-tracker/dashboard/index.html (plus og-image.png and favicons) into this folder, runs a privacy check,
# and commits + pushes to origin/main only if something changed. Quiet; exits 0 when nothing changed.
# The privacy check found nothing to scrub in the final redesigned dashboard, so SCRUB=0 (no rewriting).
# Set SCRUB=1 to strip local filesystem paths from the published copy if they ever appear.
set -euo pipefail

SITE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="/workspace/sleepdeez-tracker/dashboard/index.html"
DST="$SITE_DIR/index.html"
SCRUB="${SCRUB:-0}"
BRANCH="main"

cd "$SITE_DIR"
[ -f "$SRC" ] || { echo "publish.sh: source not found: $SRC" >&2; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "publish.sh: $SITE_DIR is not a git repo" >&2; exit 1; }

TMP="$(mktemp "$SITE_DIR/.index.html.tmp.XXXXXX")"
trap 'rm -f "$TMP"' EXIT
cp "$SRC" "$TMP"

if [ "$SCRUB" = "1" ]; then
  sed -i -E 's#file://(/workspace|/home|/cursor|/Users)[^"'"'"' <>)]*#\1#g; s#/(workspace|home/box|cursor/stores)/[^"'"'"' <>)]*##g' "$TMP"
fi

# Privacy check on the copy that would be published. Refuse to publish if anything sensitive shows up.
PROBLEMS=0
check() { # label regex
  local n
  n="$(grep -cE "$2" "$TMP" || true)"
  if [ "$n" != "0" ]; then
    echo "publish.sh: privacy check FAILED ($1: $n match(es)); nothing published" >&2
    grep -noE ".{0,60}($2).{0,60}" "$TMP" | head -5 >&2 || true
    PROBLEMS=1
  fi
}
check "local filesystem path" '(/workspace/|/home/box|/cursor/stores|file://)'
check "GitHub/API token"      '(ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|ghu_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16})'
check "email address"         '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.(com|net|org|io)\b'
[ "$PROBLEMS" = "0" ] || exit 2

touch "$SITE_DIR/.nojekyll"

if cmp -s "$TMP" "$DST"; then
  rm -f "$TMP"; trap - EXIT
else
  mv "$TMP" "$DST"; trap - EXIT
fi

# Static assets for link previews and the browser tab icon (og-image.png, favicon.svg, favicon-32.png, apple-touch-icon.png),
# plus robots.txt (disallow all; the page also carries a noindex,nofollow meta tag, which is the part search engines honor on a project site).
for a in og-image.png favicon.svg favicon-32.png apple-touch-icon.png robots.txt; do
  if [ -f "/workspace/sleepdeez-tracker/dashboard/$a" ]; then cp "/workspace/sleepdeez-tracker/dashboard/$a" "$SITE_DIR/$a"; fi
done

git add -A -- index.html .nojekyll publish.sh robots.txt og-image.png favicon.svg favicon-32.png apple-touch-icon.png
if git diff --cached --quiet; then
  # Nothing new locally; still make sure the remote has our latest commit.
  if git rev-parse -q --verify "refs/remotes/origin/$BRANCH" >/dev/null && \
     [ "$(git rev-parse HEAD)" = "$(git rev-parse "refs/remotes/origin/$BRANCH")" ]; then
    exit 0
  fi
  git push -q origin "HEAD:$BRANCH"
  exit 0
fi

STAMP="$(TZ=America/Los_Angeles date '+%Y-%m-%d %I:%M %p PT')"
git commit -q -m "Update SleepDeez dashboard ($STAMP)"
git push -q origin "HEAD:$BRANCH"
echo "publish.sh: published $STAMP ($(git rev-parse --short HEAD))"
