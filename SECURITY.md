# Security Policy

## Supported versions

TinyFerry is pre-release software. Security fixes currently target the latest commit on `main`.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting feature rather than opening a public issue. Include reproduction steps, affected versions, and the expected impact when possible.

## Current limitations

- Transfers are authorized with a random bearer token exchanged during QR pairing.
- Development builds use HTTP on the local network and are not end-to-end encrypted.
- A malicious party with access to the pairing QR code or stored token can impersonate the paired phone.
- TinyFerry should currently be used only on trusted local networks.

