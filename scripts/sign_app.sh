#!/bin/bash
# Signs with GhostMenu's self-signed certificate when it is available, or ad-hoc
# otherwise (pull requests and contributor builds). The certificate is used from a
# temporary keychain, so nothing is added to the login keychain.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:?Pass the app bundle to sign}"
DIR="${GHOST_MENU_SIGNING_DIR:-$HOME/Library/Application Support/GhostMenu/Signing}"
WORK_DIR="$(mktemp -d)"
KEYCHAIN="$WORK_DIR/signing.keychain-db"
ORIGINAL_KEYCHAINS=()
cleanup() {
    if (( ${#ORIGINAL_KEYCHAINS[@]} )); then
        security list-keychains -d user -s "${ORIGINAL_KEYCHAINS[@]}"
    fi
    security delete-keychain "$KEYCHAIN" 2>/dev/null || true
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT
umask 077
if [[ -n "${SIGNING_IDENTITY_P12:-}" ]]; then
    printf '%s' "$SIGNING_IDENTITY_P12" | base64 --decode > "$WORK_DIR/identity.p12"
    printf '%s' "${SIGNING_IDENTITY_PASSWORD:?Set SIGNING_IDENTITY_PASSWORD}" > "$WORK_DIR/password"
elif [[ -f "$DIR/identity.p12" ]]; then
    cp "$DIR/identity.p12" "$DIR/password" "$WORK_DIR/"
else
    echo "No signing certificate available; signing ad-hoc."
    codesign --force --sign - "$APP"
    exit 0
fi

KEYCHAIN_PASSWORD="$(uuidgen)"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$WORK_DIR/identity.p12" -k "$KEYCHAIN" -f pkcs12 \
    -P "$(tr -d '\n' < "$WORK_DIR/password")" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
IDENTITY="$(cat Support/SigningCertificate.sha1)"
# codesign only finds identities in searchable keychains. Restored on exit.
while IFS= read -r LINE; do ORIGINAL_KEYCHAINS+=("$LINE"); done \
    < <(security list-keychains -d user | sed -E 's/^ *"(.*)"$/\1/')
security list-keychains -d user -s "$KEYCHAIN" "${ORIGINAL_KEYCHAINS[@]}"
codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --timestamp=none "$APP"
# Pin the requirement macOS stores with the Accessibility permission.
codesign --display --requirements - "$APP" 2>/dev/null | grep -qi "$IDENTITY" || {
    echo "The app is not tied to the expected signing certificate." >&2
    exit 1
}
