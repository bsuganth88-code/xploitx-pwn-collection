# Security Notice

Every challenge in this repository is **intentionally vulnerable software**,
built for authorized CTF competitions and isolated educational labs only.

- Do not deploy any challenge container on a public or production network
  without reviewing `infrastructure/docker/` hardening settings yourself.
- Do not reuse challenge binaries, exploits, or techniques against systems you
  do not own or have explicit authorization to test.
- Official flags and `solution/` writeups are kept out of participant-facing
  distributions (see `.gitignore`).

## Reporting a real security issue in this repository's own tooling

If you find a vulnerability in the *infrastructure* (the scaffolding, scripts,
or CI — not the intentional challenge bugs themselves), report it privately
rather than opening a public issue:

- **Contact:** bsuganth6@gmail.com (Suganth B / Phantom Security)
- Please allow a reasonable period to address the report before public
  disclosure.

(Confirm or swap this contact before making the repository public.)
