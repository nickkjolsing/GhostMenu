#!/bin/bash
# Build, verify, and package the Apple silicon app for GitHub Releases.
set -euo pipefail
cd "$(dirname "$0")/.."

./build.sh
VERSION="$(cat version.txt)"
ARCHIVE="GhostMenu-${VERSION}-macOS-arm64.zip"
mkdir -p dist
rm -f "dist/$ARCHIVE" "dist/$ARCHIVE.sha256" dist/appcast.xml
ditto -c -k --sequesterRsrc --keepParent build/GhostMenu.app "dist/$ARCHIVE"
(
    cd dist
    shasum -a 256 "$ARCHIVE" > "$ARCHIVE.sha256"
)

# Verify the downloaded form, including its signature and executable permissions.
VERIFY_DIR="$(mktemp -d)"
trap 'rm -rf "$VERIFY_DIR"' EXIT
ditto -x -k "dist/$ARCHIVE" "$VERIFY_DIR"
plutil -lint "$VERIFY_DIR/GhostMenu.app/Contents/Info.plist"
codesign --verify --deep --strict "$VERIFY_DIR/GhostMenu.app"
test -x "$VERIFY_DIR/GhostMenu.app/Contents/MacOS/GhostMenu"
python3 scripts/verify_release.py "dist/$ARCHIVE" "$VERSION" "$(git rev-parse HEAD)"
KEY_FILE="${GHOST_MENU_UPDATE_KEY_FILE:-$HOME/Library/Application Support/GhostMenu/Updates/private-key}"
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" || -f "$KEY_FILE" ]]; then
    bash scripts/create_appcast.sh
    python3 scripts/verify_release.py "dist/$ARCHIVE" "$VERSION" "$(git rev-parse HEAD)" --require-appcast
else
    echo "No update signing key available; packaged app without a publishable update feed."
fi
echo "Packaged dist/$ARCHIVE"
