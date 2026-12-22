# Changelog

## Unreleased - infrastructure hardening (branch `infra/hardening-audit`)
Builds on the v1.2 remediation (absolute interpreter, digest pinning,
Compose-secret flag) and keeps those decisions.
- Audit and remediation docs: `INFRASTRUCTURE_AUDIT.md`, `DOCKER_REMEDIATION.md`,
  `FLAG_MANAGEMENT.md`, `CI_CD_PLAN.md` (these complement, not replace,
  `DOCKER_REMEDIATION_NOTES.md` and `FLAG_MANAGEMENT_POLICY.md`).
- Docker templates: `ubuntu:24.04` pinned to its published index digest in both
  stages (not yet pulled or built), `image-digests.lock` + `check-pins.sh` /
  `pin-images.sh`, socat session cap and idle timeout, hardened Compose
  defaults (ineffective secret `mode:` removed), `.dockerignore` template.
- Makefile template: correct Full/Partial RELRO flags for Ubuntu 24.04,
  `check-loader`, conditional strip, no `ldd`, `RUNTIME_DIR` variable.
- Scripts: `validate-all.sh` extended (binary, loader wiring, checksec vs the
  mitigation matrix, flag hygiene, empty-set handling); `build-all.sh`
  fail-closed; new `deploy-flag.sh`, `scan-secrets.sh`, mitigation profiles.
- `tests/infra/run-tests.sh` (benign fixture only); proposed CI workflows under
  `infrastructure/ci/` (not active).

## v1.2 — 2026-12-21 (Phase 0 audit remediation)
- Fixed CASCADE's canary disclosure model: previously only accounted for
  the known-zero low byte; now discloses all 8 bytes via one length-based
  echo.
- Fixed Docker interpreter path: PT_INTERP set to an absolute path
  (`/home/ctf/ld.so.2`), not relative — a relative path is not reliable for
  the kernel's direct exec of the binary via socat.
- Both Dockerfile stages now pin the base image by digest, not tag (digest
  itself left as a documented placeholder — no registry access from this
  session to resolve a real one).
- Flag is no longer baked into the Docker image. Injected at container
  start via a Compose secret; full model in `FLAG_MANAGEMENT_POLICY.md`.
- `scripts/validate-all.sh` rewritten to be fail-closed (removed the
  `|| true` around `checksec`; missing required tools now hard-fail).
- Added a realistic Account 02/03 workload split (02: vuln + exploit only;
  03: Docker/docs on every challenge) and a workload/pace checkpoint after
  Phase 2, without changing who's assigned what at the org-chart level.
- `ret2csu` kept explicitly unverified, unchanged, per instruction.
- New documents: `DOCKER_REMEDIATION_NOTES.md`, `FLAG_MANAGEMENT_POLICY.md`,
  `QA_REQUIREMENTS.md`, `PHASE_0_AUDIT_REMEDIATION.md`.

## v1.1 — 2026-12-20
- Fixed Challenge 04 mitigation conflict: Full RELRO is incompatible with a
  GOT-overwrite win path; retargeted to a `.data` function-pointer table.
- Specified Challenge 01's canary disclosure mechanism (explicit-length echo
  before the vulnerable read).
- Flagged Challenge 02's `ret2csu` gadget assumption as unverified pending
  compilation; added a Phase 2 verification step and fallback.
- Specified the Docker libc/loader reproducibility pipeline end to end.
- Corrected team assignments (Account 03 → Infrastructure Engineer, no
  exploit work; Account 04 → QA, Account 05 → Independent Auditor).
- Updated per-challenge ownership.
- Repository scaffolding created (this commit).

## v1.0 — 2026-12-20
- Initial architecture, five challenge concepts, compilation/Docker
  standards, repo structure, five-account workflow, QA procedure, roadmap.
