#!/usr/bin/env bash
# version-bump.sh — bump vani's VERSION and prep CHANGELOG header.
#
# Usage:  ./scripts/version-bump.sh X.Y.Z
#
# What this does:
#   1. Writes X.Y.Z to VERSION (cyrius.cyml's `version = "${file:VERSION}"` picks it up automatically).
#   2. Renames the `## [Unreleased]` heading in CHANGELOG.md to `## [X.Y.Z] — YYYY-MM-DD` and re-inserts an empty `## [Unreleased]` above it.
#
# What this does NOT do:
#   - Commit. The user handles all git operations.
#   - Tag. Tag after the commit lands.
#   - Push. Pushing the tag fires .github/workflows/release.yml.
#
# Both files are checked BEFORE either is written (1.3.1): through 1.3.0
# VERSION was written first, so a bump refused for a missing
# `## [Unreleased]` was left half-applied, and a re-run then exited 0
# with "nothing to do" and no CHANGELOG section.
#
# After running:
#   - cyrius distlib && cyrius distlib core  (both bundles carry the version
#     line in their header; CI's drift gate checks both).
#   - Review the diff (git diff VERSION CHANGELOG.md dist/).
#   - Commit + tag + push when ready.

set -euo pipefail

if [ $# -ne 1 ]; then
    echo "Usage: $0 <X.Y.Z>" >&2
    exit 1
fi

NEW="$1"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Validate semver shape
if ! echo "$NEW" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    echo "error: '$NEW' is not semver X.Y.Z" >&2
    exit 1
fi

NEWPAT="$(printf '%s' "$NEW" | sed 's/\./\\./g')"
OLD="$(tr -d '[:space:]' < "$ROOT/VERSION")"
if [ "$OLD" = "$NEW" ]; then
    # Only "nothing to do" when the CHANGELOG really has the release's
    # own heading — otherwise a half-applied bump is being re-run.
    if ! grep -qE "^## \[$NEWPAT\]" "$ROOT/CHANGELOG.md"; then
        echo "error: VERSION is $NEW but CHANGELOG.md has no '## [$NEW]' heading" >&2
        exit 1
    fi
    echo "VERSION already $NEW — nothing to do" >&2
    exit 0
fi

# CHANGELOG: rename `## [Unreleased]` → `## [X.Y.Z] — YYYY-MM-DD` and
# re-insert an empty `## [Unreleased]` above it. Refuses if
# `## [Unreleased]` isn't found — that means the previous release
# already rolled it forward and this script is being run in the wrong
# order — and refuses BEFORE VERSION is touched.
if ! grep -q '^## \[Unreleased\]' "$ROOT/CHANGELOG.md"; then
    echo "error: CHANGELOG.md has no '## [Unreleased]' heading — refusing to bump" >&2
    exit 1
fi

DATE="$(date -u +%Y-%m-%d)"
echo "$NEW" > "$ROOT/VERSION"
echo "VERSION: $OLD → $NEW"

# em-dash: U+2014. Match the existing convention.
sed -i "0,/^## \[Unreleased\]/ s||## [Unreleased]\n\n## [$NEW] — $DATE|" "$ROOT/CHANGELOG.md"

echo "CHANGELOG.md: '## [Unreleased]' → '## [$NEW] — $DATE' (with new empty Unreleased above)"
echo
echo "Next:"
echo "  cd $ROOT"
echo "  cyrius distlib && cyrius distlib core   # regenerate both bundles"
echo "  git diff VERSION CHANGELOG.md dist/"
echo "  git add -A && git commit -m 'release $NEW'"
echo "  git tag $NEW && git push --tags"
