#!/usr/bin/env bash

set -euo pipefail
umask 077

# Find the Project Directory & PKI Directory
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" # ex:- BASE_DIR="/home/kali/iss-tls-lab"
PKI_DIR="$BASE_DIR/pki" # ex:- PKI_DIR="$BASE_DIR/pki"

# Prevent Overwriting Existing PKI
if [[ -e "$PKI_DIR" ]]; then # -e : Path exists
    echo "PKI directory already exists."
    echo "Existing certificates will not be overwritten."
    exit 1
fi

# Create and Enter Directory
mkdir -p "$PKI_DIR"
cd "$PKI_DIR"

# Root CA
# -x509: Generate a self-signed Root CA certificate (Trust Anchor).
openssl req -x509 -newkey rsa:2048 \
    -noenc -sha256 -days 3650 \
    -keyout root-ca.key \
    -out root-ca.crt \
    -subj "/CN=ISS Root CA" \
    -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
    -addext "keyUsage=critical,keyCertSign,cRLSign"

# root-ca.key: Root CA private key.
# root-ca.crt: Digital certificate containing the Root CA public key.
# basicConstraints: Defines the certificate as a CA with path length 1.
# keyCertSign: Permission to sign certificates.
# cRLSign: Permission to sign certificate revocation lists.

# Intermediate CA
# Generate the Intermediate CA private key and CSR.
openssl req -new -newkey rsa:2048 \
    -noenc \
    -keyout intermediate-ca.key \
    -out intermediate-ca.csr \
    -subj "/CN=ISS Intermediate CA"

# -noenc: Save the private key without a password.
# This allows automated operation without manual password input.
# intermediate-ca.key: Intermediate CA private key.
# intermediate-ca.csr: Certificate Signing Request.

# Create an Extensions file (.ext) to define the Intermediate CA's permissions.
# SKI & AKI link the Intermediate CA to the Root CA in the trust chain.
cat > intermediate-ca.ext <<'EXT'
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EXT

# Sign Intermediate CA Certificate
openssl x509 -req \
    -in intermediate-ca.csr \
    -CA root-ca.crt \
    -CAkey root-ca.key \
    -CAcreateserial \
    -out intermediate-ca.crt \
    -days 1825 -sha256 \
    -extfile intermediate-ca.ext

# -in: Intermediate CA CSR.
# -CA: Root CA certificate (Signing Authority).
# -CAkey: Root CA private key.
# -CAcreateserial: Generate a certificate serial number.
# -extfile: Apply the Intermediate CA extensions.

# Server Certificate

# Generate Server Private Key & CSR
openssl req -new -newkey rsa:2048 \
    -noenc \
    -keyout server.key \
    -out server.csr \
    -subj "/CN=secure-test.local"

# server.key: Server private key.
# server.csr: Server Certificate Signing Request.
# -noenc: Store the server private key without a password for automated use.

# Define Server Certificate Extensions
cat > server.ext <<'EXT'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:secure-test.local
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid,issuer
EXT

# Sign Server Certificate
openssl x509 -req \
    -in server.csr \
    -CA intermediate-ca.crt \
    -CAkey intermediate-ca.key \
    -CAcreateserial \
    -out server.crt \
    -days 365 -sha256 \
    -extfile server.ext

# -in: Server CSR.
# -CA: Intermediate CA certificate.
# -CAkey: Intermediate CA private key.
# -CAcreateserial: Generate a certificate serial number.
# -out: Signed server certificate.
# -extfile: Apply server certificate extensions.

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
