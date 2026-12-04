#!/bin/bash
# Publishes a GitHub release: builds the app, tags the current commit, and uploads the zip.
# Usage: scripts/release.sh <version>      e.g. scripts/release.sh 1.1.0
# Set the version in Packaging/Info.plist (CFBundleShortVersionString) and commit first.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh <version>}"
TAG="v$VERSION"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "Commit or stash your changes first. The release must match a commit." >&2
    exit 1
fi

PLIST_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Packaging/Info.plist)"
if [[ "$PLIST_VERSION" != "$VERSION" ]]; then
    echo "Packaging/Info.plist says $PLIST_VERSION, not $VERSION. Update it and commit first." >&2
    exit 1
fi

if git rev-parse "$TAG" >/dev/null 2>&1; then
    echo "Tag $TAG already exists." >&2
    exit 1
fi

scripts/package.sh --zip

git tag -a "$TAG" -m "Shelves $VERSION"
git push origin "$TAG"

NOTES_FILE="$(mktemp)"
trap 'rm -f "$NOTES_FILE"' EXIT
cat > "$NOTES_FILE" <<'NOTES'
Shelves VERSION_PLACEHOLDER for macOS 26 or later.

**Install**

1. Unzip `Shelves.zip` and drag `Shelves.app` to Applications.
2. Double-click it. macOS will block it, because the app isn't notarised by Apple.
3. Open **System Settings → Privacy & Security**, scroll down to the message about Shelves, and click **Open Anyway**. Confirm when asked.

After that first approval, Shelves opens normally.

If you'd rather use Terminal, run this once instead of step 3:

    xattr -dr com.apple.quarantine "/Applications/Shelves.app"

**Search needs a free YouTube Data API key.** Add it under **Shelves → Settings**.
NOTES
sed -i '' "s/VERSION_PLACEHOLDER/$VERSION/" "$NOTES_FILE"

gh release create "$TAG" build/Shelves.zip --title "Shelves $VERSION" --notes-file "$NOTES_FILE"

echo "Released $TAG"
