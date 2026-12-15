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
openssl req -x509 -newkey rsa:2048 \ # -x509 : Self-Signed Certificate (Root CA => Trust Anchor )
    -noenc -sha256 -days 3650 \
    -keyout root-ca.key \ # Private Key
    -out root-ca.crt \ # Digital Certificate containing the Public Key
    -subj "/CN=ISS Root CA" \ # Name of our Root CA
    -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
    -addext "keyUsage=critical,keyCertSign,cRLSign" # keyCertSign:Permission to sign certificates , cRLSign:certificate revocation lists  

# Intermediate CA
openssl req -new -newkey rsa:2048 \ # Creates a CSR
    -noenc \ # Save private key without a password (allows Nginx & scripts to run automatically without manual input)
    -keyout intermediate-ca.key \ # Private Key
    -out intermediate-ca.csr \ # CSR
    -subj "/CN=ISS Intermediate CA"
    
# Create an Extensions file (.ext) to define the Intermediate CA's permissions
# SKI & AKI link the Intermediate CA to the Root CA in the trust chain
cat > intermediate-ca.ext <<'EXT' 
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash 
authorityKeyIdentifier=keyid,issuer 
EXT

# Sign Intermediate CA Certificate
openssl x509 -req \
    -in intermediate-ca.csr \ # CSR
    -CA root-ca.crt \ # Signing Authority
    -CAkey root-ca.key \ # Root CA Private Key
    -CAcreateserial \ # Certificate Serial Number & creates root-ca.srl
    -out intermediate-ca.crt \
    -days 1825 -sha256 \
    -extfile intermediate-ca.ext # Apply Extensions

# Server certificate

# Generate Server Private Key & CSR
openssl req -new -newkey rsa:2048 \ # CSR 
    -noenc \ # Save private key without a password (allows Nginx & scripts to run automatically without manual input)
    -keyout server.key \
    -out server.csr \
    -subj "/CN=secure-test.local"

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
    -in server.csr \ # CSR
    -CA intermediate-ca.crt \
    -CAkey intermediate-ca.key \
    -CAcreateserial \ # Certificate Serial Number & creates intermediate-ca.srl
    -out server.crt \ #server.crt  → Signed Digital Certificate
    -days 365 -sha256 \
    -extfile server.ext # Apply Extensions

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
