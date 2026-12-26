#!/bin/bash
# Creates GhostMenu's self-signed code signing certificate, once.
#
# macOS ties the Accessibility permission to an app's signing identity. An ad-hoc
# signature changes with every build, so each update would lose the permission.
# This certificate stays the same. It does not satisfy Gatekeeper or notarization.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR="${GHOST_MENU_SIGNING_DIR:-$HOME/Library/Application Support/GhostMenu/Signing}"
FINGERPRINT=Support/SigningCertificate.sha1

fingerprint() {
    /usr/bin/openssl x509 -in "$DIR/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g'
}
if [[ -f "$DIR/identity.p12" ]]; then
    if [[ -f "$FINGERPRINT" && "$(cat "$FINGERPRINT")" != "$(fingerprint)" ]]; then
        echo "The saved certificate does not match $FINGERPRINT." >&2
        exit 1
    fi
else
    # Never silently replace the identity of an app people have already installed.
    if [[ -f "$FINGERPRINT" ]]; then
        echo "A certificate is already published. Restore its files to $DIR instead of making a new one." >&2
        exit 1
    fi
    umask 077
    mkdir -p "$DIR"
    WORK_DIR="$(mktemp -d)"
    trap 'rm -rf "$WORK_DIR"' EXIT
    cat > "$WORK_DIR/config" <<'CONFIG'
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = GhostMenu Self-Signed
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONFIG
    /usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -sha256 -days 7300 \
        -config "$WORK_DIR/config" -keyout "$WORK_DIR/key.pem" -out "$DIR/certificate.pem" 2>/dev/null
    /usr/bin/openssl rand -hex 24 > "$DIR/password"
    /usr/bin/openssl pkcs12 -export -name "GhostMenu Self-Signed" -passout "file:$DIR/password" \
        -inkey "$WORK_DIR/key.pem" -in "$DIR/certificate.pem" -out "$DIR/identity.p12"
fi
fingerprint > "$FINGERPRINT"
echo "Certificate fingerprint: $(cat "$FINGERPRINT")"
echo "Private files saved in: $DIR (keep a secure backup)"
