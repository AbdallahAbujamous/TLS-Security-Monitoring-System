# TLS Security Monitoring System

Information Systems Security - Phase 2
Princess Sumaya University for Technology (PSUT)

## Overview

A Bash-based TLS security monitoring system that integrates
OpenSSL, Nmap and curl to assess digital certificates,
TLS configurations and HTTPS services through automated checks.

The system was developed and evaluated in a controlled
Kali Linux laboratory using Nginx and a local PKI.

## Features

- Certificate collection and inspection
- Certificate expiration analysis
- Hostname and DNS SAN validation
- Certificate trust chain verification
- Public key and signature strength analysis
- TLS protocol and cipher suite assessment
- HTTPS connectivity validation
- HTTP-to-HTTPS redirection checks
- Severity-based alerts and remediation recommendations
- Color-coded terminal output
- Timestamped monitoring reports
- Periodic execution using Cron

## Requirements

- Linux (tested on Kali Linux)
- Bash
- OpenSSL
- Nmap with ssl-enum-ciphers
- curl
- Standard GNU command-line utilities
- Nginx (for reproducing the laboratory)
- Cron and flock (for scheduled monitoring)

## Project Structure

    iss-tls-lab/
    ├── scripts/
    │   ├── tls-monitor.sh
    │   └── setup-pki.sh
    ├── evidence/
    │   └── nginx-baseline.conf
    ├── pki/        # Locally generated, excluded from Git
    ├── reports/    # Automatically generated, excluded from Git
    ├── .gitignore
    └── README.md

## Usage

Make the script executable:

    chmod +x scripts/tls-monitor.sh

Run the default laboratory assessment:

    ./scripts/tls-monitor.sh

Display a compact, color-coded summary:

    ./scripts/tls-monitor.sh --summary

Monitor a specified authorized target:

    ./scripts/tls-monitor.sh HOST PORT CA_FILE

Default parameters:

| Parameter | Default |
|---|---|
| Host | secure-test.local |
| Port | 443 |
| CA file | pki/root-ca.crt |
| Reports | reports/ |

A working HTTPS service and an appropriate trusted CA
certificate are required before running the assessment.

## Security Policy

The implemented laboratory policy includes:

- RSA public keys of at least 2048 bits
- SHA-256 with RSA certificate signatures
- Valid certificates and matching DNS SAN
- Successful certificate chain verification
- TLS 1.2 and TLS 1.3 only
- Approved AES-GCM and ChaCha20-Poly1305 cipher suites
- Successful HTTPS requests
- HTTP-to-HTTPS redirection

This is a project-specific security baseline rather than
a comprehensive TLS compliance standard.

## Certificate Expiration Thresholds

| Remaining Validity | Severity |
|---|---|
| More than 30 days | PASS |
| More than 7 and up to 30 days | WARNING |
| Up to 7 days | CRITICAL |
| Expired | CRITICAL |

## Assessment Status

| Status | Normal Exit Code |
|---|---|
| COMPLIANT | 0 |
| WARNING | 1 |
| NON-COMPLIANT | 2 |
| INCOMPLETE | 3 |

## Experimental Scenarios

The system was evaluated against ten scenarios:

1. Secure baseline
2. Untrusted self-signed certificate
3. Expired certificate
4. Hostname mismatch
5. Incomplete certificate chain
6. Legacy TLS protocols
7. Weak cipher suite
8. Unavailable TLS service
9. Certificate expiry warning
10. Critical certificate expiry warning

All ten scenarios produced the expected overall status.

## Automated Monitoring

Cron can be configured to execute the monitoring script
periodically. The flock utility prevents overlapping scans.

Reports are automatically generated and stored locally
in the reports directory.

## Security and Ethical Use

Use this system only on services that you own or are
explicitly authorized to assess.

Private keys, locally generated certificates, backup
scripts and monitoring logs are excluded from the repository.

The system provides remediation recommendations but
does not automatically modify server configurations.

## Limitations

The prototype was evaluated on a single local Nginx server.
It does not provide external notification delivery,
certificate revocation checking or automatic remediation.
Further testing is required before production deployment.

## Reproducing the Laboratory

Perform the following steps on a fresh Kali Linux
virtual machine dedicated to laboratory testing.

### 1. Install dependencies

    sudo apt update
    sudo apt install -y nginx openssl nmap curl cron util-linux

### 2. Generate the local PKI

From the repository root:

    bash scripts/setup-pki.sh

Existing PKI files will not be overwritten.

### 3. Configure local hostname resolution

    echo "127.0.0.1 secure-test.local" | sudo tee -a /etc/hosts

### 4. Install the server certificates

    sudo mkdir -p /etc/nginx/ssl/secure-test

    sudo install -m 644 pki/fullchain.pem \
      /etc/nginx/ssl/secure-test/fullchain.pem

    sudo install -m 600 pki/server.key \
      /etc/nginx/ssl/secure-test/server.key

### 5. Create the test website

    sudo mkdir -p /var/www/secure-test

    echo "<h1>TLS Security Monitoring Lab</h1>" | \
      sudo tee /var/www/secure-test/index.html

### 6. Configure Nginx

    sudo install -m 644 evidence/nginx-baseline.conf \
      /etc/nginx/sites-available/secure-test

    sudo ln -s /etc/nginx/sites-available/secure-test \
      /etc/nginx/sites-enabled/secure-test

    sudo nginx -t
    sudo systemctl enable --now nginx
    sudo systemctl reload nginx

### 7. Verify the secure baseline

    curl --cacert pki/root-ca.crt -I https://secure-test.local

    bash scripts/tls-monitor.sh --summary

Expected result:

    Passed checks    : 10
    Warnings         : 0
    Critical issues  : 0
    Scan errors      : 0

    OVERALL STATUS: COMPLIANT

### 8. Configure periodic monitoring (Optional)

Enable the Cron service:

    sudo systemctl enable --now cron

Create the reports directory:

    mkdir -p reports

Edit the user crontab:

    crontab -e

Example schedule for hourly monitoring:

    0 * * * * /usr/bin/flock -n /absolute/path/iss-tls-lab/reports/.monitor.lock /bin/bash /absolute/path/iss-tls-lab/scripts/tls-monitor.sh >> /absolute/path/iss-tls-lab/reports/cron.log 2>&1

Replace /absolute/path/iss-tls-lab with the actual
absolute path to the cloned repository.

During the laboratory experiments, a one-minute
schedule was used to validate automated execution.
