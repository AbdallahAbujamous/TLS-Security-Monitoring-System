# Experimental Reports

Add only **original, verified, sanitized** logs captured from the controlled experiments.
Do not fabricate missing per-check outcomes. Keep local generated logs in the root `reports/` directory excluded by `.gitignore`.

Recommended file naming: `baseline.log`, `self-signed.log`, `expired.log`, `hostname-mismatch.log`, `incomplete-chain.log`, `legacy-tls.log`, `weak-cipher.log`, `unavailable-service.log`, `near-expiry-19-days.log`, `near-expiry-4-days.log`.

Before publishing logs, remove personal usernames, absolute home paths, private IPs not necessary to reproduction, secrets, and private key material. Preserve findings and statuses. If logs are missing, record that transparently rather than recreating them as experimental measurements.
