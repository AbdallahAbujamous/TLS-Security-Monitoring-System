#!/usr/bin/env bash

set -euo pipefail
umask 077

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKI_DIR="$BASE_DIR/pki"

if [[ -e "$PKI_DIR" ]]; then
    echo "PKI directory already exists."
    echo "Existing certificates will not be overwritten."
    exit 1
fi

mkdir -p "$PKI_DIR"
cd "$PKI_DIR"

# Root CA
openssl req -x509 -newkey rsa:2048 \
    -noenc -sha256 -days 3650 \
    -keyout root-ca.key \
    -out root-ca.crt \
    -subj "/CN=ISS Root CA" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
    -addext "keyUsage=critical,keyCertSign,cRLSign"

# Intermediate CA
openssl req -new -newkey rsa:2048 \
    -noenc \
    -keyout intermediate-ca.key \
    -out intermediate-ca.csr \
    -subj "/CN=ISS Intermediate CA"

cat > intermediate-ca.ext <<'EXT'
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EXT

openssl x509 -req \
    -in intermediate-ca.csr \
    -CA root-ca.crt \
    -CAkey root-ca.key \
    -CAcreateserial \
    -out intermediate-ca.crt \
    -days 1825 -sha256 \
    -extfile intermediate-ca.ext

# Server certificate
openssl req -new -newkey rsa:2048 \
    -noenc \
    -keyout server.key \
    -out server.csr \
    -subj "/CN=secure-test.local"

cat > server.ext <<'EXT'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:secure-test.local
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EXT

openssl x509 -req \
    -in server.csr \
    -CA intermediate-ca.crt \
    -CAkey intermediate-ca.key \
    -CAcreateserial \
    -out server.crt \
    -days 365 -sha256 \
    -extfile server.ext

# Complete certificate chain
cat server.crt intermediate-ca.crt > fullchain.pem

# Verify certificate chain and hostname
openssl verify \
    -CAfile root-ca.crt \
    -untrusted intermediate-ca.crt \
    -verify_hostname secure-test.local \
    -purpose sslserver \
    server.crt

echo "PKI setup completed successfully."
