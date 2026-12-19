#!/usr/bin/env bash 
# Interpreter => Bash

# Summary display mode
if [[ "${1:-}" == "--summary" ]]; then # if 1st argument == "--summary"
    shift # Remove the first argument

    # Run the same script and filter its output using AWK
    # "$@" passes all remaining arguments after shift.
    bash "${BASH_SOURCE[0]}" "$@" 2>&1 | \
    awk '
        #### Display essential scan information
        
        /^Report file|^Target|^Port|^Scan Time|^Days remaining/ {
            print
        }

        #### Display passed checks in green
        /^\[PASS\]/ {
            print "\033[1;32m[PASS]\033[0m" substr($0,7)
        }

        #### Display warnings in yellow
        /^\[WARNING\]/ {
            print "\033[1;33m[WARNING]\033[0m" substr($0,10)
        }

        #### Display critical findings in red
        /^\[CRITICAL\]/ {
            print "\033[1;31m[CRITICAL]\033[0m" substr($0,11)
        }

        #### Display scan errors in red
        /^\[ERROR\]/ {
            print "\033[1;31m[ERROR]\033[0m" substr($0,8)
        }

        #### Display the summary heading in cyan
        /SECURITY ASSESSMENT SUMMARY/ {
            print "\n\033[1;36m========================================"
            print "       SECURITY ASSESSMENT SUMMARY"
            print "========================================\033[0m"
        }

        #### Display passed checks counter
        /^Passed checks/ {
            print "\033[1;32m" $0 "\033[0m"
        }

        #### Display warnings counter
        /^Warnings/ {
            print "\033[1;33m" $0 "\033[0m"
        }

        #### Display critical issues and errors counters
        /^Critical issues|^Scan errors/ {
            print "\033[1;31m" $0 "\033[0m"
        }

        #### Display compliant status in green
        /^OVERALL STATUS: COMPLIANT$/ {
            print "\n\033[1;32m" $0 "\033[0m"
        }

        #### Display non-compliant status in red
        /^OVERALL STATUS: NON-COMPLIANT$/ {
            print "\n\033[1;31m" $0 "\033[0m"
        }

        #### Display warning or incomplete status in yellow
        /^OVERALL STATUS: (WARNING|INCOMPLETE)$/ {
            print "\n\033[1;33m" $0 "\033[0m"
        }
    '

    # Preserve the original monitoring script exit code
    exit "${PIPESTATUS[0]}"
fi

# Terminal colors
# global Variables
GREEN=''
YELLOW=''
RED=''
CYAN=''
RESET=''

# if [[ -t 1 ]] : Checks whether STDOUT is connected to a terminal. ,  Use colored output only in an interactive terminal; keep plain text for files/logs
if [[ -t 1 ]]; then
    GREEN='\033[1;32m'
    YELLOW='\033[1;33m'
    RED='\033[1;31m'
    CYAN='\033[1;36m'
    RESET='\033[0m'
fi

# Security counters
PASS_COUNT=0  # Number of successful checks
WARNING_COUNT=0 # Number of security warnings
CRITICAL_COUNT=0 # Number of critical security findings
ERROR_COUNT=0  # Number of scan execution errors

# Display and count security findings (Function with two arguments)
finding() {
    # Local Variables
    local level="$1" # Security severity level( $1 argument)
    local message="$2" # Finding description ( $2 Argument)
    local color="" # Default color

    # Select color and increment the appropriate counter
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

    # Print the colored severity label and message
        # %b    → $color
        # %s    → $level
        # %b    → $RESET
        # %s    → $message
    printf "%b[%s]%b %s\n" \
        "$color" "$level" "$RESET" "$message"
}

#######################

# Full mode 

# Project directories
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" # ${BASH_SOURCE[0]} : Get the current script path
REPORT_DIR="$BASE_DIR/reports"

# Configure the monitoring target with default values
HOST="${1:-secure-test.local}"
PORT="${2:-443}"
CA_FILE="${3:-$BASE_DIR/pki/root-ca.crt}"

# # Record the scan start date and time
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S %Z') # ex:- 2026-12-16 03:50:24 +03

# Automated reporting
mkdir -p "$REPORT_DIR" || exit 3 # Create the reports directory or exit on failure

REPORT_TIMESTAMP=$(date '+%Y%m%d_%H%M%S') # Generate a timestamp for the report filename
# Create a unique report file
REPORT_FILE=$(mktemp \
    "$REPORT_DIR/${HOST}_${PORT}_${REPORT_TIMESTAMP}_XXXXXX.log") \
    || exit 3
    
# Display output and save a clean copy to the report
# tee : A tool that duplicates output to multiple destinations.
# sed : A stream editor used here to remove ANSI codes.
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

    # Connect to the target and extract its certificate in PEM(Privacy Enhanced Mail) format
CERTIFICATE=$(timeout 15 openssl s_client \
    -connect "$HOST:$PORT" \
    -servername "$HOST" \
    </dev/null 2>/dev/null | \
    openssl x509 -outform PEM 2>/dev/null) #Extract the Certificate
    
# Handle certificate retrieval failure
if [[ -z "$CERTIFICATE" ]]; then # -z : String is empty 
    finding ERROR "Unable to retrieve server certificate." # finding Function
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

# if "$CERTIFICATE" is not empty
finding PASS "Server certificate retrieved successfully."

# Certificate information
echo
echo "[2] Certificate Information"

# Display certificate information
echo "$CERTIFICATE" | openssl x509 -noout \
    -subject -issuer -dates \
    -ext subjectAltName

# Display Cryptographic Information
echo "$CERTIFICATE" | openssl x509 -noout -text | \
    grep -E 'Signature Algorithm|Public Key Algorithm|Public-Key:' # grep : أداة للبحث عن الأسطر المطابقة لنمط معين.

    
# Certificate expiration analysis
echo
echo "[3] Certificate Expiration Analysis"

# Extract the certificate expiration date
EXPIRY_DATE=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -enddate | cut -d= -f2-)
    
# Convert the expiration date to Unix timestamp
if ! EXPIRY_EPOCH=$(date -d "$EXPIRY_DATE" +%s); then # EXPIRY_EPOCH  → Certificate expiration time
    finding ERROR "Unable to parse certificate expiry date."
    exit 1
fi

# Get the current Unix timestamp
CURRENT_EPOCH=$(date +%s) # CURRENT_EPOCH → Current time

# Calculate remaining validity in seconds and days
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

# Extract the Subject Alternative Name extension
SAN_INFO=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -ext subjectAltName 2>/dev/null)
    
# Check if the certificate matches the target hostname
HOSTNAME_RESULT=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -checkhost "$HOST" 2>&1)

# Require a DNS SAN and a matching hostname
# Validate Both Conditions : First Condition — DNS SAN Exists , Second Condition — Hostname Matches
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

# Connect to the server and verify its certificate chain
TRUST_RESULT=$(timeout 15 openssl s_client \
    -connect "$HOST:$PORT" \
    -servername "$HOST" \
    -CAfile "$CA_FILE" \
    -verify_return_error \
    -brief </dev/null 2>&1)

# Capture the verification command exit status
# 0 : Command completed successfully
# Non-zero : Command failed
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

# Extract detailed certificate information
CERT_DETAILS=$(echo "$CERTIFICATE" | \
    openssl x509 -noout -text)

# Extract the public key algorithm
KEY_ALGORITHM=$(echo "$CERT_DETAILS" | \
    awk -F': ' '/Public Key Algorithm:/ {print $2; exit}')

# Extract the public key size in bits
KEY_SIZE=$(echo "$CERT_DETAILS" | \
    sed -nE 's/.*Public-Key: \(([0-9]+) bit\).*/\1/p' | \
    head -n 1)

# Extract the certificate signature algorithm
SIGNATURE_ALGORITHM=$(echo "$CERT_DETAILS" | \
    awk -F': ' '/Signature Algorithm:/ {print $2; exit}')

echo "Key algorithm       : $KEY_ALGORITHM"
echo "Key size            : $KEY_SIZE bits"
echo "Signature algorithm : $SIGNATURE_ALGORITHM"

# Public Key Security Policy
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

# Execute Nmap with a 90-second timeout to prevent hanging
NMAP_RESULT=$(timeout 90 nmap -sV -p "$PORT" \
    --script ssl-enum-ciphers "$HOST" 2>&1) # extract TLS version and Cipher suites 

# store Exit Status
NMAP_EXIT=$?

# Check if the Nmap scan failed or returned no TLS data
# First Condition — Execution Failure , Second Condition — Missing TLS Information
if [[ $NMAP_EXIT -ne 0 ]] || \
    ! grep -qE 'TLSv[0-9]+\.[0-9]+:' <<< "$NMAP_RESULT"; then

    finding ERROR "Unable to complete TLS configuration analysis."

else
    # Extract and sort unique TLS protocol versions
    PROTOCOLS=$(echo "$NMAP_RESULT" | \
        grep -oE 'TLSv[0-9]+\.[0-9]+:' | \
        tr -d ':' | sort -u)

    echo "Supported protocols:"
    echo "$PROTOCOLS"

    # Check for TLS versions outside the approved policy
    if grep -qvxE 'TLSv1\.2|TLSv1\.3' <<< "$PROTOCOLS"; then # -v : searching for lines that do not match
        finding CRITICAL "Unapproved TLS protocol detected."
        echo "Remediation: Allow only TLS 1.2 and TLS 1.3."
    else
        finding PASS "TLS versions meet the security policy."
    fi

    # Extract and sort unique supported cipher suites
    CIPHERS=$(echo "$NMAP_RESULT" | \
        awk '/^[|][[:space:]]+TLS_[A-Z0-9_]+ / {print $2}' | \
        sort -u)

    echo
    echo "Supported cipher suites:"
    echo "$CIPHERS"

    # Approved cipher suites
    APPROVED_CIPHERS='TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256|TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384|TLS_(AKE_WITH_)?AES_128_GCM_SHA256|TLS_(AKE_WITH_)?AES_256_GCM_SHA384|TLS_(AKE_WITH_)?CHACHA20_POLY1305_SHA256'

    if [[ -z "$CIPHERS" ]]; then # -z : empty ?

        finding ERROR "Unable to identify supported cipher suites."

    # Unapproved Cipher Suites , -v : Find non-matching lines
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

# Send an HTTPS HEAD request using the trusted CA (Execute the HTTPS Request)
# --cacert "$CA_FILE" : Use the local Root CA file to validate the server certificate (Signature Verification)
HTTPS_RESULT=$(curl --cacert "$CA_FILE" \
    --connect-timeout 10 \
    --max-time 20 \
    -sS -I \
    "https://$HOST:$PORT/" 2>&1)

# Capture the curl exit status
HTTPS_EXIT=$?

# Successful HTTPS Communication
if [[ $HTTPS_EXIT -eq 0 ]]; then

    # Extract HTTP Status Code
    HTTP_STATUS=$(echo "$HTTPS_RESULT" | \
        awk '/^HTTP\// {print $2; exit}')

    echo "HTTP status code: $HTTP_STATUS"

    if [[ "$HTTP_STATUS" == "200" ]]; then
        finding PASS "HTTPS connection successful."
    else
        finding WARNING "HTTPS returned an unexpected HTTP status."
        echo "Remediation: Check web server availability."
    fi

# Certificate Verification Failure
elif [[ $HTTPS_EXIT -eq 60 ]]; then # 60 : failure in verifying the other party's certificate.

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

# Send an HTTP HEAD request 
HTTP_RESULT=$(curl -sS -I \
    --connect-timeout 10 \
    --max-time 20 \
    "http://$HOST/" 2>&1)
    
# Capture the curl exit status
HTTP_EXIT=$?

# Extract the HTTP redirection status code
REDIRECT_STATUS=$(echo "$HTTP_RESULT" | \
    awk '/^HTTP\// {print $2; exit}')

# Extract Redirect Location ==> our goal is to extract the redirect URL from the response headers
REDIRECT_LOCATION=$(echo "$HTTP_RESULT" | \
    tr -d '\r' | awk 'tolower($1)=="location:" {print $2; exit}')

#Build the Expected Location
EXPECTED_LOCATION="https://$HOST/"

if [[ "$PORT" != "443" ]]; then
    EXPECTED_LOCATION="https://$HOST:$PORT/" # for custom HTTPS Port
fi

# Evaluate HTTP Redirection
if [[ $HTTP_EXIT -ne 0 ]]; then # Execution Error

    finding ERROR "Unable to complete HTTP redirection check."

#Correct Redirection
# 301 , 308 ==> Permanent Redirect
# First Condition — Approved Status Code , Second Condition — Correct Destination
elif [[ "$REDIRECT_STATUS" == "301" || \
        "$REDIRECT_STATUS" == "308" ]] && \
     [[ "$REDIRECT_LOCATION" == "$EXPECTED_LOCATION" ]]; then

    echo "HTTP status : $REDIRECT_STATUS"
    echo "Location    : $REDIRECT_LOCATION"
    finding PASS "HTTP-to-HTTPS redirection configured correctly."

# Incorrect or Missing Redirection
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
