# QA Requirements

Status: v1.2 — adds the fail-closed policy from the Phase 0 audit
(2026-12-21) to the testing pipeline first specified in v1.0/v1.1.

## Pipeline per challenge

1. Build + `checksec` → confirm binary properties match
   `CHALLENGE_SPECIFICATIONS.md`'s mitigation matrix.
2. Local exploit dev against the raw binary + matching libc.
3. Docker build test (`scripts/validate-all.sh`).
4. Remote test → run `solve.py` against the running container exactly as a
   player would connect; confirm the correct flag.
5. Negative/unintended-path review → check for shortcuts, leftover debug
   symbols, backdoors.
6. Resource-limit test → memory/CPU/pids caps hold under load.
7. Independent review (Account 04) + QA sign-off (Account 05).

## Fail-closed policy (new this round)

`scripts/validate-all.sh` previously ran `checksec --file=... || true` —
meaning a checksec failure, or checksec simply not being installed, was
silently swallowed and the script reported success regardless. That is
fail-*open*: a validation step whose entire job is to catch problems was
structured so that it couldn't actually block anything.

**Policy, effective immediately:**

- Every mandatory validation command (`checksec`, `docker build`, and any
  future addition to this pipeline) either passes or stops the run. No
  mandatory check is wrapped in `|| true`, `2>/dev/null`'d into silence, or
  conditionally skipped because a tool happened to be missing.
- A missing required tool (`checksec`, `docker`, etc.) is itself a hard
  failure of the validation run, not a reason to skip the step it would
  have performed.
- `scripts/validate-all.sh` has been rewritten accordingly: it checks for
  required tools up front and exits non-zero if any are absent, and no
  longer has a soft-fail path around `checksec` or `docker build`.
- The same standard applies to the PR template's evidence section and the
  QA report below: an inconclusive or unobtainable result is recorded as
  `BLOCKED` or `NOT TESTED`, never left blank and never treated as an
  implicit pass. "I couldn't verify this" and "this passed" are not
  interchangeable, and the gate must treat them differently.

## QA report template (→ `reports/validation/`)

```
# QA Report — Challenge 0X: <name>
Build: <commit hash>, image: <tag>
checksec output: [paste — a missing or failed checksec run is BLOCKED, not PASS]
Local exploit: PASS / FAIL / NOT TESTED — [transcript or reason]
Docker exploit: PASS / FAIL / NOT TESTED — [transcript or reason]
Resource limits: PASS / FAIL
Unintended-solution review: [notes]
Sign-off: APPROVED / BLOCKED (reason)
```

No challenge is marked READY without a QA report in this format. Every
`NOT TESTED` or `BLOCKED` is stated explicitly — never omitted, never
implied as passing by leaving it off the report.
