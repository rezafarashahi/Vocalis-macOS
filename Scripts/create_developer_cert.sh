#!/bin/bash
#
# Generates a self-signed Code Signing certificate and imports it into the login
# keychain to prevent macOS from resetting app permissions on every rebuild.
#
set -euo pipefail

CERT_NAME="Vocalis Development"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

# Clean up any existing certificates with the same name to prevent ambiguity
echo "==> Cleaning up any existing '$CERT_NAME' certificates..."
if security find-certificate -c "$CERT_NAME" -a -Z "$KEYCHAIN" >/dev/null 2>&1; then
    security find-certificate -c "$CERT_NAME" -a -Z "$KEYCHAIN" | grep "SHA-1 hash:" | cut -d' ' -f3 | while read -r hash; do
        echo "    Deleting certificate with hash $hash..."
        security delete-certificate -Z "$hash" "$KEYCHAIN" || true
    done
fi

echo "==> Generating self-signed code signing certificate for '$CERT_NAME'..."

# Create a temporary directory for cert generation files
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Generate OpenSSL config with Code Signing extensions
cat > "$TMP_DIR/codesign.cnf" <<EOF
[ req ]
default_bits = 2048
default_md = sha256
prompt = no
distinguished_name = dn
x509_extensions = v3_req

[ dn ]
CN = $CERT_NAME

[ v3_req ]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

# Generate key and cert
openssl req -x509 -config "$TMP_DIR/codesign.cnf" -days 3650 \
  -out "$TMP_DIR/codesign_cert.pem" \
  -keyout "$TMP_DIR/codesign_key.pem" \
  -newkey rsa:2048 -nodes

# Convert to PKCS#12 (.p12) format with legacy encryption for macOS Keychain compatibility
openssl pkcs12 -export -legacy -out "$TMP_DIR/codesign_cert.p12" \
  -inkey "$TMP_DIR/codesign_key.pem" \
  -in "$TMP_DIR/codesign_cert.pem" \
  -passout pass:vocalis

# Import the .p12 into the user login keychain
echo "==> Importing certificate into login keychain..."
security import "$TMP_DIR/codesign_cert.p12" \
  -k "$KEYCHAIN" \
  -P "vocalis" \
  -T /usr/bin/codesign

# Configure trust settings to Always Trust for code signing
echo "==> Configuring trust settings (you may be prompted for your macOS password)..."
security add-trusted-cert -d -r trustRoot -k "$KEYCHAIN" "$TMP_DIR/codesign_cert.pem"

echo "==> Done! Certificate '$CERT_NAME' successfully created and trusted."
