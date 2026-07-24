#!/bin/bash
# One-time setup: creates a stable self-signed code-signing certificate so that
# Accessibility/Input Monitoring grants survive rebuilds during development.
# Ad-hoc signing (`codesign --sign -`) gives the binary a new identity on every
# rebuild, so macOS forgets the permission grant each time — this cert fixes that.
set -euo pipefail

CERT_NAME="BetterAccent Dev"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

if security find-certificate -c "$CERT_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "Certificate '$CERT_NAME' already exists in login keychain. Nothing to do."
  exit 0
fi

echo "Generating self-signed code-signing certificate '$CERT_NAME'..."
openssl req -new -newkey rsa:2048 -x509 -days 3650 -nodes \
  -keyout "$WORKDIR/dev.key" -out "$WORKDIR/dev.crt" \
  -subj "/CN=$CERT_NAME" \
  -addext "basicConstraints=critical,CA:false" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=codeSigning"

PASS="$(openssl rand -base64 24)"
# -legacy: macOS's Security framework can't import OpenSSL 3.x's modern
# AES256/SHA256 PKCS12 encoding, only the older RC2/3DES+SHA1 one.
openssl pkcs12 -export -legacy -out "$WORKDIR/dev.p12" \
  -inkey "$WORKDIR/dev.key" -in "$WORKDIR/dev.crt" -passout "pass:$PASS"

echo "Importing into login keychain (pre-authorized for codesign, no prompts)..."
security import "$WORKDIR/dev.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign

echo "Done. Future builds will sign with '$CERT_NAME' instead of ad-hoc."
