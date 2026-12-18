# TLS Security Monitoring System

**Information Systems Security — Phase 2**  
Princess Sumaya University for Technology (PSUT)

An automated, Bash-based system for assessing TLS certificates, server security configurations, and HTTPS connectivity.

Developed as an Information Systems Security (ISS) academic project, the system combines **OpenSSL**, **Nmap**, and **curl** into a single monitoring workflow. It identifies security issues, classifies findings by severity, recommends corrective actions, and generates timestamped reports for ongoing monitoring.

The prototype was evaluated in a controlled Kali Linux environment using Nginx and a local Public Key Infrastructure (PKI).

## Contents

- [How It Works](#how-it-works)
- [Features](#features)
- [Requirements](#requirements)
- [Project Structure](#project-structure)
- [Getting Started](#getting-started)
- [Usage](#usage)
- [Security Policy](#security-policy)
- [Assessment Results](#assessment-results)
- [Automated Monitoring](#automated-monitoring)
- [Troubleshooting](#troubleshooting)
- [Scope and Limitations](#scope-and-limitations)

## How It Works

Each assessment follows four main stages:

1. **Collect:** Retrieve the server certificate and inspect its properties.
2. **Assess:** Check certificate validity, hostname, trust chain, cryptographic settings, TLS protocols, cipher suites, and HTTPS connectivity.
3. **Classify:** Assign a severity to each finding and calculate the overall assessment status.
4. **Report:** Display the results, provide remediation recommendations for detected issues, and save a timestamped report.

| Tool | Role |
|---|---|
| OpenSSL | Certificate inspection, expiration, hostname and trust validation |
| Nmap | TLS protocol and cipher suite enumeration using `ssl-enum-ciphers` |
| curl | HTTPS connectivity, certificate verification and HTTP-to-HTTPS redirection |
| Bash | Integration, security rules, severity classification and reporting |
| Cron | Scheduled execution |
| flock | Prevention of overlapping scheduled scans that share the same lock |

## Features

- Automated certificate collection and inspection
- Certificate expiration analysis with 30-day and 7-day alert thresholds
- Hostname and DNS Subject Alternative Name (SAN) validation
- Certificate trust chain verification
- Public key and signature algorithm assessment
- Detection of unapproved TLS protocols and cipher suites
- HTTPS connectivity and HTTP-to-HTTPS redirection checks
- Severity-based findings and remediation recommendations
- Full and compact color-coded terminal output
- Timestamped local monitoring reports
- Scheduled execution through Cron

## Requirements

| Component | Purpose |
|---|---|
| Linux (tested on Kali Linux) | Execution environment |
| Bash and GNU command-line utilities | Script execution and output processing |
| OpenSSL, Nmap, curl | Security assessment |
| Git | Cloning the repository |
| Nginx | Reproducing the local laboratory |
| Cron and util-linux (`flock`) | Optional scheduled monitoring |

## Project Structure

```text
iss-tls-lab/
├── scripts/
│   ├── tls-monitor.sh          # Main monitoring script
│   └── setup-pki.sh            # Local PKI generation
├── evidence/
│   └── nginx-baseline.conf     # Secure Nginx configuration
├── pki/                       # Generated certificates and keys
├── reports/                   # Generated monitoring reports
├── .gitignore
└── README.md
```

The `pki/` and `reports/` directories are generated locally and excluded from Git. The repository contains the scripts and baseline configuration needed to reproduce the laboratory.

## Getting Started

The following steps reproduce the secure baseline on a dedicated Kali Linux virtual machine. If you already have an authorized HTTPS service to assess, complete step 1 and continue to [Usage](#usage).

### 1. Install dependencies and clone the repository

```bash
sudo apt update
sudo apt install -y git nginx openssl nmap curl cron util-linux

git clone https://github.com/AbdallahAbujamous/TLS-Security-Monitoring-System.git iss-tls-lab

cd iss-tls-lab

# Use the original laboratory implementation
git checkout --detach 3c77cad183d7249f445f3bd39d5a589bb8af5d36
```

The original laboratory implementation is pinned above for reproducibility. The current main branch includes additional study annotations, some of which interrupt Bash line continuations. Use the original commit for the setup and assessment commands in this guide.

Run the remaining setup commands from the repository root.

### 2. Generate the local PKI

```bash
bash scripts/setup-pki.sh
```

The script creates a Root CA, an Intermediate CA, a server certificate for `secure-test.local`, and a complete certificate chain.

It refuses to overwrite an existing PKI directory. If the directory already exists, verify its contents before proceeding.

### 3. Configure local hostname resolution

Check whether the hostname is already configured:

```bash
getent hosts secure-test.local
```

If no matching entry exists, add the local mapping:

```bash
echo "127.0.0.1 secure-test.local" | sudo tee -a /etc/hosts
```

The hostname should resolve to `127.0.0.1` in the laboratory.

### 4. Install the server certificate and private key

```bash
sudo mkdir -p /etc/nginx/ssl/secure-test

sudo install -m 644 pki/fullchain.pem \
    /etc/nginx/ssl/secure-test/fullchain.pem

sudo install -m 600 pki/server.key \
    /etc/nginx/ssl/secure-test/server.key
```

The full chain contains the server and intermediate certificates. The private key is installed with restricted permissions.

### 5. Create the test website

```bash
sudo mkdir -p /var/www/secure-test
sudo chmod 755 /var/www/secure-test

echo '<h1>TLS Security Monitoring Lab</h1>' | \
    sudo tee /var/www/secure-test/index.html

sudo chmod 644 /var/www/secure-test/index.html
```

These permissions allow the Nginx worker to read the test page.

### 6. Configure and start Nginx

```bash
sudo install -m 644 evidence/nginx-baseline.conf \
    /etc/nginx/sites-available/secure-test
```

Enable the site if its symbolic link does not already exist:

```bash
sudo ln -s /etc/nginx/sites-available/secure-test \
    /etc/nginx/sites-enabled/secure-test
```

If the link already exists, verify that it points to the correct configuration rather than creating it again.

Validate and apply the configuration:

```bash
sudo nginx -t && \
    sudo systemctl enable --now nginx && \
    sudo systemctl reload nginx && sleep 2
```

The supplied configuration enables the laboratory HTTPS service on port 443 and redirects HTTP requests to HTTPS.

### 7. Verify the secure baseline

```bash
curl -I http://secure-test.local/
curl --cacert pki/root-ca.crt -I https://secure-test.local/

bash scripts/tls-monitor.sh --summary
```

Expected results:

- HTTP: `301 Moved Permanently`, redirecting to HTTPS.
- HTTPS: `200 OK`, with successful certificate verification.
- Monitoring system:

```text
========================================
       SECURITY ASSESSMENT SUMMARY
========================================

Passed checks    : 10
Warnings         : 0
Critical issues  : 0
Scan errors      : 0

OVERALL STATUS: COMPLIANT
========================================
```

## Usage

From the repository root, run a full assessment:

```bash
bash scripts/tls-monitor.sh
```

Display a compact, color-coded assessment:

```bash
bash scripts/tls-monitor.sh --summary
```

### Monitor a different target

The script accepts a hostname, port, and trusted CA file as positional arguments.

```text
bash scripts/tls-monitor.sh [--summary] [HOST] [PORT] [CA_FILE]
```

| Parameter | Default | Description |
|---|---|---|
| HOST | `secure-test.local` | Target hostname |
| PORT | `443` | HTTPS service port |
| CA_FILE | `pki/root-ca.crt` | Trusted CA certificate or bundle |

For example, to assess a separately configured local service:

```bash
bash scripts/tls-monitor.sh --summary exam-test.local 9443 \
    pki/exam-pki/root2.crt
```

This example requires the target hostname, HTTPS service, HTTP redirect and CA file to be configured beforehand.

Passing new arguments changes the monitoring target; it does not create or modify a server.

### Reports

Every assessment generates a timestamped report in the local `reports/` directory, including when summary mode is used.

```bash
ls -lt reports/
```

### Exit Codes

Inspect the script's exit code immediately after an assessment:

```bash
bash scripts/tls-monitor.sh --summary
echo $?
```

## Security Policy

The system evaluates findings against a project-specific security baseline.

| Check | Required Condition |
|---|---|
| Certificate validity | Not expired; expiration thresholds applied |
| Hostname | Matching DNS SAN |
| Trust | Successful certificate verification using the configured trust settings |
| Public key | RSA, at least 2048 bits |
| Certificate signature | SHA-256 with RSA |
| TLS protocols | Only TLS 1.2 and/or TLS 1.3 |
| TLS 1.2 cipher suites | Approved ECDHE-RSA suites using AES-128-GCM or AES-256-GCM |
| TLS 1.3 cipher suites | Approved AES-128-GCM, AES-256-GCM or ChaCha20-Poly1305 suites |
| HTTPS | Successful certificate verification and HTTP status 200 |
| HTTP redirection | HTTP status 301 or 308 pointing to the expected HTTPS URL |

The policy was informed by security guidance, including NIST and OWASP recommendations, but is specific to this implementation. It is not a comprehensive compliance standard.

### Certificate Expiration Thresholds

| Remaining Validity | Severity |
|---|---|
| More than 30 days | PASS |
| More than 7 days and up to 30 days | WARNING |
| More than 0 days and up to 7 days | CRITICAL |
| Expired | CRITICAL |

## Assessment Results

### Overall Status

| Status | Normal Exit Code | Interpretation |
|---|---:|---|
| COMPLIANT | 0 | All assessed checks passed |
| WARNING | 1 | Warnings detected, with no critical findings or scan errors |
| NON-COMPLIANT | 2 | At least one critical issue was detected |
| INCOMPLETE | 3 | One or more checks could not be completed, with no detected critical issue |

Critical findings take precedence over scan errors and warnings in the final assessment. An unavailable service is therefore not incorrectly reported as compliant.

### Laboratory Validation

Ten controlled scenarios were evaluated to verify the implemented detection and classification rules.

| Scenario | Expected Status | Observed Status |
|---|---|---|
| Secure baseline | COMPLIANT | COMPLIANT |
| Untrusted self-signed certificate | NON-COMPLIANT | NON-COMPLIANT |
| Expired certificate | NON-COMPLIANT | NON-COMPLIANT |
| Hostname mismatch | NON-COMPLIANT | NON-COMPLIANT |
| Incomplete certificate chain | NON-COMPLIANT | NON-COMPLIANT |
| Legacy TLS protocols | NON-COMPLIANT | NON-COMPLIANT |
| Weak cipher suite | NON-COMPLIANT | NON-COMPLIANT |
| Unavailable TLS service | INCOMPLETE | INCOMPLETE |
| Certificate expiry within 30 days (but more than 7 days) | WARNING | WARNING |
| Certificate expiry within 7 days | NON-COMPLIANT | NON-COMPLIANT |

All ten scenarios produced their expected overall status in the laboratory. These results demonstrate the prototype's behavior under the tested conditions, rather than a general detection accuracy rate.

## Automated Monitoring

Cron allows assessments to run periodically without manual intervention.

Enable Cron and create the report directory:

```bash
sudo systemctl enable --now cron
mkdir -p reports
pwd
crontab -e
```

Use the absolute repository path shown by `pwd` in the following example. Add the entire Cron entry as a single line:

```cron
0 * * * * /usr/bin/flock -n /absolute/path/iss-tls-lab/reports/.monitor.lock /bin/bash /absolute/path/iss-tls-lab/scripts/tls-monitor.sh >> /absolute/path/iss-tls-lab/reports/cron.log 2>&1
```

- `0 * * * *` runs the assessment at the beginning of every hour.
- `flock -n` skips a scheduled run if another process holds the same lock.
- `cron.log` stores the scheduled command output and errors.
- Individual timestamped reports are also generated by the monitoring script.

Verify the schedule and recent reports:

```bash
crontab -l
systemctl is-active cron
ls -lt reports/
tail -n 15 reports/cron.log
```

A one-minute schedule (`* * * * *`) was used during the laboratory experiments to verify automatic execution. Hourly execution is an example of a monitoring schedule.

## Troubleshooting

| Symptom | What to Check |
|---|---|
| Unable to retrieve the server certificate | Hostname resolution, Nginx status, listening port |
| Certificate verification failed | Trusted CA file, expiration date and complete certificate chain |
| Hostname mismatch | Certificate DNS SAN and requested hostname |
| HTTPS returns 403 Forbidden | Website directory and index file permissions |
| Unexpected TLS protocol or cipher suite | Active Nginx settings and the monitoring policy |
| No scheduled reports | Cron service, crontab entry, absolute paths and log output |

Useful diagnostic commands for the original laboratory:

```bash
getent hosts secure-test.local
systemctl is-active nginx
sudo nginx -t
sudo ss -tlnp | grep nginx
curl --cacert pki/root-ca.crt -I https://secure-test.local/
```

## Scope and Limitations

This project is a research and educational prototype, evaluated on a local Nginx laboratory server. Its results should not be interpreted as a guarantee of production security.

- The cryptographic policy uses a defined allowlist rather than supporting every secure TLS deployment.
- The assessed HTTPS service is expected to return status 200 and follow the defined HTTP redirection policy.
- Alerts and remediation recommendations are displayed locally and saved in reports; external notification delivery is not implemented.
- Certificate revocation checking and automatic remediation are not implemented.
- Further testing across different servers, configurations and simultaneous faults is required before production deployment.

## Security and Ethical Use

Use this system only on services you own or are explicitly authorized to assess.

Private keys, generated certificates, backup files and monitoring logs should remain outside version control.

The monitoring script identifies issues and recommends actions without automatically modifying the target server.
