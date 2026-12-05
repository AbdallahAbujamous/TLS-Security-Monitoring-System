#!/usr/bin/env bash

# Summary display mode
if [[ "${1:-}" == "--summary" ]]; then
    shift

    bash "${BASH_SOURCE[0]}" "$@" 2>&1 | \
    awk '
        /^Report file|^Target|^Port|^Scan Time|^Days remaining/ {
            print
        }
        /^\[PASS\]/ {
            print "\033[1;32m[PASS]\033[0m" substr($0,7)
        }
        /^\[WARNING\]/ {
            print "\033[1;33m[WARNING]\033[0m" substr($0,10)
        }
        /^\[CRITICAL\]/ {
            print "\033[1;31m[CRITICAL]\033[0m" substr($0,11)
        }
        /^\[ERROR\]/ {
            print "\033[1;31m[ERROR]\033[0m" substr($0,8)
        }
        /SECURITY ASSESSMENT SUMMARY/ {
            print "\n\033[1;36m========================================"
            print "       SECURITY ASSESSMENT SUMMARY"
            print "========================================\033[0m"
        }
        /^Passed checks/ {
            print "\033[1;32m" $0 "\033[0m"
        }
        /^Warnings/ {
            print "\033[1;33m" $0 "\033[0m"
        }
        /^Critical issues|^Scan errors/ {
            print "\033[1;31m" $0 "\033[0m"
        }
        /^OVERALL STATUS: COMPLIANT$/ {
            print "\n\033[1;32m" $0 "\033[0m"
        }
        /^OVERALL STATUS: NON-COMPLIANT$/ {
            print "\n\033[1;31m" $0 "\033[0m"
        }
        /^OVERALL STATUS: (WARNING|INCOMPLETE)$/ {
            print "\n\033[1;33m" $0 "\033[0m"
        }
    '

    exit "${PIPESTATUS[0]}"
fi

# Terminal colors
GREEN=''
YELLOW=''
RED=''
CYAN=''
RESET=''

if [[ -t 1 ]]; then
    GREEN='\033[1;32m'
    YELLOW='\033[1;33m'
    RED='\033[1;31m'
    CYAN='\033[1;36m'
    RESET='\033[0m'
fi

# Security counters
PASS_COUNT=0
WARNING_COUNT=0
CRITICAL_COUNT=0
ERROR_COUNT=0

# Display and count security findings
finding() {
    local level="$1"
    local message="$2"
    local color=""

    case "$level" in
        PASS)
            color="$GREEN"
            ((PASS_COUNT+=1))
            ;;
        WARNING)
            color="$YELLOW"
            ((WARNING_COUNT+=1))
            ;;
        CRITICAL)
            color="$RED"
            ((CRITICAL_COUNT+=1))
            ;;
        ERROR)
            color="$RED"
            ((ERROR_COUNT+=1))
            ;;
    esac

    printf "%b[%s]%b %s\n" \
        "$color" "$level" "$RESET" "$message"
}

# TLS Security Monitoring System
# Information Systems Security - Phase 2


# Project directories
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="$BASE_DIR/reports"

# Target configuration
HOST="${1:-secure-test.local}"
PORT="${2:-443}"
CA_FILE="${3:-$BASE_DIR/pki/root-ca.crt}"

# Monitoring timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S %Z')

# Automated reporting
mkdir -p "$REPORT_DIR" || exit 3

REPORT_TIMESTAMP=$(date '+%Y%m%d_%H%M%S')

REPORT_FILE=$(mktemp \
    "$REPORT_DIR/${HOST}_${PORT}_${REPORT_TIMESTAMP}_XXXXXX.log") \
    || exit 3

exec > >(tee >(sed -E 's/\x1B\[[0-9;]*m//g' > "$REPORT_FILE")) 2>&1

echo "Report file  : $REPORT_FILE"

# Display monitoring information
echo "========================================"
echo "     TLS Security Monitoring System"
echo "========================================"
echo "Target       : $HOST"
echo "Port         : $PORT"
echo "Trusted CA   : $CA_FILE"
echo "Scan Time    : $TIMESTAMP"
echo "========================================"

# Certificate collection
echo
echo "[1] Certificate Collection"

CERTIFICATE=$(timeout 15 openssl s_client \
    -connect "$HOST:$PORT" \
    -servername "$HOST" \
    </dev/null 2>/dev/null | \
    openssl x509 -outform PEM 2>/dev/null)

if [[ -z "$CERTIFICATE" ]]; then
    finding ERROR "Unable to retrieve server certificate."
    echo "Remediation: Check service availability and network connectivity."

    echo
    echo "========================================"
    echo "       SECURITY ASSESSMENT SUMMARY"
    echo "========================================"

    echo "Passed checks    : $PASS_COUNT"
    echo "Warnings         : $WARNING_COUNT"
    echo "Critical issues  : $CRITICAL_COUNT"
    echo "Scan errors      : $ERROR_COUNT"

    printf "\n%bOVERALL STATUS: INCOMPLETE%b\n" \
        "$YELLOW" "$RESET"

    exit 3
fi

finding PASS "Server certificate retrieved successfully."

# Certificate information
echo
echo "[2] Certificate Information"

echo "$CERTIFICATE" | openssl x509 -noout \
    -subject -issuer -dates \
    -ext subjectAltName

echo "$CERTIFICATE" | openssl x509 -noout -text | \
    grep -E 'Signature Algorithm|Public Key Algorithm|Public-Key:'
# Certificate expiration analysis
echo
echo "[3] Certificate Expiration Analysis"

EXPIRY_DATE=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -enddate | cut -d= -f2-)

if ! EXPIRY_EPOCH=$(date -d "$EXPIRY_DATE" +%s); then
    finding ERROR "Unable to parse certificate expiry date."
    exit 1
fi

CURRENT_EPOCH=$(date +%s)

SECONDS_LEFT=$((EXPIRY_EPOCH - CURRENT_EPOCH))
DAYS_LEFT=$((SECONDS_LEFT / 86400))

echo "Expiration date : $EXPIRY_DATE"
echo "Days remaining  : $DAYS_LEFT"

if (( SECONDS_LEFT <= 0 )); then
    finding CRITICAL "Certificate has expired."
    echo "Remediation: Replace the expired certificate immediately."

elif (( SECONDS_LEFT <= 7 * 86400 )); then
    finding CRITICAL "Certificate expires within 7 days."
    echo "Remediation: Renew the certificate urgently."

elif (( SECONDS_LEFT <= 30 * 86400 )); then
    finding WARNING "Certificate expires within 30 days."
    echo "Remediation: Schedule certificate renewal."

else
    finding PASS "Certificate is not approaching expiry."
fi


# Hostname validation
echo
echo "[4] Hostname Validation"

SAN_INFO=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -ext subjectAltName 2>/dev/null)

HOSTNAME_RESULT=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -checkhost "$HOST" 2>&1)

if grep -q 'DNS:' <<< "$SAN_INFO" && \
    grep -Fxq "Hostname $HOST does match certificate" \
    <<< "$HOSTNAME_RESULT"; then

    finding PASS "Certificate hostname matches the target."

else

    finding CRITICAL "Certificate hostname mismatch or missing DNS SAN."
    echo "Remediation: Reissue the certificate with the correct SAN."

fi

# Trust validation
echo
echo "[5] Certificate Trust Validation"

TRUST_RESULT=$(timeout 15 openssl s_client \
    -connect "$HOST:$PORT" \
    -servername "$HOST" \
    -CAfile "$CA_FILE" \
    -verify_return_error \
    -brief </dev/null 2>&1)

TRUST_EXIT=$?

if [[ $TRUST_EXIT -eq 0 ]] && \
    grep -q "Verification: OK" <<< "$TRUST_RESULT"; then

    finding PASS "Certificate chain verification successful."

else
    finding CRITICAL "Certificate verification failed."

    echo "$TRUST_RESULT" | \
        grep -E 'verify error|Verification error|error:'

    echo "Remediation: Check certificate validity, trusted CA and intermediate certificates."
fi

# Key and signature strength analysis
echo
echo "[6] Key and Signature Strength Analysis"

CERT_DETAILS=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -text)

KEY_ALGORITHM=$(echo "$CERT_DETAILS" | \
    awk -F': ' '/Public Key Algorithm:/ {print $2; exit}')

KEY_SIZE=$(echo "$CERT_DETAILS" | \
    sed -nE 's/.*Public-Key: \(([0-9]+) bit\).*/\1/p' | \
    head -n 1)

SIGNATURE_ALGORITHM=$(echo "$CERT_DETAILS" | \
    awk -F': ' '/Signature Algorithm:/ {print $2; exit}')

echo "Key algorithm       : $KEY_ALGORITHM"
echo "Key size            : $KEY_SIZE bits"
echo "Signature algorithm : $SIGNATURE_ALGORITHM"

if [[ "$KEY_ALGORITHM" == "rsaEncryption" ]] && \
    [[ "$KEY_SIZE" =~ ^[0-9]+$ ]] && \
    (( KEY_SIZE >= 2048 )); then

    finding PASS "Public key meets the security baseline."

else
    finding CRITICAL "Public key does not meet the security baseline."
    echo "Remediation: Use an RSA key of at least 2048 bits."
fi

if [[ "$SIGNATURE_ALGORITHM" == "sha256WithRSAEncryption" ]]; then

    finding PASS "Signature algorithm meets the security baseline."

else
    finding CRITICAL "Signature algorithm does not meet the security baseline."
    echo "Remediation: Use the approved SHA-256 with RSA signature algorithm."
fi

# TLS configuration analysis
echo
echo "[7] TLS Protocol and Cipher Analysis"
echo "Running Nmap security scan..."

NMAP_RESULT=$(timeout 90 nmap -sV -p "$PORT" \
    --script ssl-enum-ciphers "$HOST" 2>&1)

NMAP_EXIT=$?

if [[ $NMAP_EXIT -ne 0 ]] || \
    ! grep -qE 'TLSv[0-9]+\.[0-9]+:' <<< "$NMAP_RESULT"; then

    finding ERROR "Unable to complete TLS configuration analysis."

else
    # Extract supported TLS versions
    PROTOCOLS=$(echo "$NMAP_RESULT" | \
        grep -oE 'TLSv[0-9]+\.[0-9]+:' | \
        tr -d ':' | sort -u)

    echo "Supported protocols:"
    echo "$PROTOCOLS"

    # Validate protocol versions
    if grep -qvxE 'TLSv1\.2|TLSv1\.3' <<< "$PROTOCOLS"; then
        finding CRITICAL "Unapproved TLS protocol detected."
        echo "Remediation: Allow only TLS 1.2 and TLS 1.3."
    else
        finding PASS "TLS versions meet the security policy."
    fi

    # Extract supported cipher suites
    CIPHERS=$(echo "$NMAP_RESULT" | \
        awk '/^[|][[:space:]]+TLS_[A-Z0-9_]+ / {print $2}' | \
        sort -u)

    echo
    echo "Supported cipher suites:"
    echo "$CIPHERS"

    # Approved cipher suites
    APPROVED_CIPHERS='TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256|TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384|TLS_(AKE_WITH_)?AES_128_GCM_SHA256|TLS_(AKE_WITH_)?AES_256_GCM_SHA384|TLS_(AKE_WITH_)?CHACHA20_POLY1305_SHA256'

    if [[ -z "$CIPHERS" ]]; then

        finding ERROR "Unable to identify supported cipher suites."

    elif UNAPPROVED_CIPHERS=$(echo "$CIPHERS" | \
        grep -vxE "$APPROVED_CIPHERS"); then

        finding CRITICAL "Unapproved cipher suites detected."
        echo "$UNAPPROVED_CIPHERS"
        echo "Remediation: Restrict TLS to approved cipher suites."

    else

        finding PASS "Cipher suites meet the security policy."

    fi
fi

# HTTPS connectivity validation
echo
echo "[8] HTTPS Connectivity Validation"

HTTPS_RESULT=$(curl --cacert "$CA_FILE" \
    --connect-timeout 10 \
    --max-time 20 \
    -sS -I \
    "https://$HOST:$PORT/" 2>&1)

HTTPS_EXIT=$?

if [[ $HTTPS_EXIT -eq 0 ]]; then

    HTTP_STATUS=$(echo "$HTTPS_RESULT" | \
        awk '/^HTTP\// {print $2; exit}')

    echo "HTTP status code: $HTTP_STATUS"

    if [[ "$HTTP_STATUS" == "200" ]]; then
        finding PASS "HTTPS connection successful."
    else
        finding WARNING "HTTPS returned an unexpected HTTP status."
        echo "Remediation: Check web server availability."
    fi

elif [[ $HTTPS_EXIT -eq 60 ]]; then

    finding CRITICAL "HTTPS certificate verification failed."
    echo "$HTTPS_RESULT"
    echo "Remediation: Check certificate validity, hostname and trust chain."

else

    finding ERROR "Unable to establish HTTPS connection."
    echo "$HTTPS_RESULT"
    echo "Remediation: Check service availability and network connectivity."

fi

# HTTP-to-HTTPS redirection
echo
echo "[9] HTTP-to-HTTPS Redirection"

HTTP_RESULT=$(curl -sS -I \
    --connect-timeout 10 \
    --max-time 20 \
    "http://$HOST/" 2>&1)

HTTP_EXIT=$?

REDIRECT_STATUS=$(echo "$HTTP_RESULT" | \
    awk '/^HTTP\// {print $2; exit}')

REDIRECT_LOCATION=$(echo "$HTTP_RESULT" | \
    tr -d '\r' | awk 'tolower($1)=="location:" {print $2; exit}')

EXPECTED_LOCATION="https://$HOST/"

if [[ "$PORT" != "443" ]]; then
    EXPECTED_LOCATION="https://$HOST:$PORT/"
fi

if [[ $HTTP_EXIT -ne 0 ]]; then

    finding ERROR "Unable to complete HTTP redirection check."

elif [[ "$REDIRECT_STATUS" == "301" || \
        "$REDIRECT_STATUS" == "308" ]] && \
     [[ "$REDIRECT_LOCATION" == "$EXPECTED_LOCATION" ]]; then

    echo "HTTP status : $REDIRECT_STATUS"
    echo "Location    : $REDIRECT_LOCATION"
    finding PASS "HTTP-to-HTTPS redirection configured correctly."

else

    finding WARNING "Expected HTTP-to-HTTPS redirection not detected."
    echo "Remediation: Configure HTTP requests to redirect to HTTPS."

fi

# Overall security assessment
echo
printf "%b========================================%b\n" "$CYAN" "$RESET"
printf "%b       SECURITY ASSESSMENT SUMMARY%b\n" "$CYAN" "$RESET"
printf "%b========================================%b\n" "$CYAN" "$RESET"

printf "%bPassed checks    : %d%b\n" "$GREEN" "$PASS_COUNT" "$RESET"
printf "%bWarnings         : %d%b\n" "$YELLOW" "$WARNING_COUNT" "$RESET"
printf "%bCritical issues  : %d%b\n" "$RED" "$CRITICAL_COUNT" "$RESET"
printf "%bScan errors      : %d%b\n" "$RED" "$ERROR_COUNT" "$RESET"

echo

if (( CRITICAL_COUNT > 0 )); then

    printf "%bOVERALL STATUS: NON-COMPLIANT%b\n" "$RED" "$RESET"
    EXIT_STATUS=2

elif (( ERROR_COUNT > 0 )); then

    printf "%bOVERALL STATUS: INCOMPLETE%b\n" "$YELLOW" "$RESET"
    EXIT_STATUS=3

elif (( WARNING_COUNT > 0 )); then

    printf "%bOVERALL STATUS: WARNING%b\n" "$YELLOW" "$RESET"
    EXIT_STATUS=1

else

    printf "%bOVERALL STATUS: COMPLIANT%b\n" "$GREEN" "$RESET"
    EXIT_STATUS=0

fi

echo "========================================"

exit "$EXIT_STATUS"
