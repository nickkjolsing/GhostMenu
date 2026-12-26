#!/bin/bash
# Builds "GhostMenu.app" into ./build. Pass --install to copy it to /Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/GhostMenu.app"
VERSION="$(cat version.txt)"
if [[ ! "$VERSION" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "version.txt must contain a stable version such as 1.0.0" >&2
    exit 1
fi
REVISION="$(git rev-parse HEAD)"

swift build --disable-keychain --disable-netrc -c release --arch arm64
BIN="$(swift build --disable-keychain --disable-netrc -c release --arch arm64 --show-bin-path)/GhostMenu"
SPARKLE_ROOT=".build/artifacts/sparkle/Sparkle"
SPARKLE_FRAMEWORK="$SPARKLE_ROOT/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
PUBLIC_KEY="$(cat Support/SparklePublicKey.txt)"
python3 - "$PUBLIC_KEY" <<'PY'
import base64, sys
if len(base64.b64decode(sys.argv[1], validate=True)) != 32:
    raise SystemExit("Invalid Sparkle public key")
PY

mkdir -p build
swiftc -parse-as-library -emit-library -static -emit-module -module-name MenuBarCore \
    -emit-module-path build/MenuBarCore.swiftmodule -o build/libMenuBarCore.a Sources/MenuBarCore/*.swift
swiftc -parse-as-library -I build -L build -lMenuBarCore -o build/make_icon scripts/make_icon.swift Sources/GhostMenu/Artwork.swift
build/make_icon
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
ditto "$SPARKLE_FRAMEWORK" "$APP/Contents/Frameworks/Sparkle.framework"
cp "$BIN" "$APP/Contents/MacOS/GhostMenu"
cp Support/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :GhostMenuRevision string $REVISION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $PUBLIC_KEY" "$APP/Contents/Info.plist"
cp build/AppIcon.icns "$APP/Contents/Resources/"
cp LICENSE "$APP/Contents/Resources/LICENSE"
cp "$SPARKLE_ROOT/LICENSE" "$APP/Contents/Resources/Sparkle.LICENSE"
bash scripts/sign_app.sh "$APP"
codesign --verify --deep --strict "$APP"

echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x GhostMenu 2>/dev/null || true
    rm -rf "/Applications/GhostMenu.app"
    cp -R "$APP" /Applications/
    open "/Applications/GhostMenu.app"
    echo "Installed to /Applications and launched"
fi
