# Changelog

## Unreleased - infrastructure hardening (branch `infra/hardening-audit`)
- Audit and remediation docs: `INFRASTRUCTURE_AUDIT.md`, `DOCKER_REMEDIATION.md`,
  `FLAG_MANAGEMENT.md`, `CI_CD_PLAN.md`.
- Docker templates: digest-pin placeholder + `image-digests.lock` (digest still
  UNRESOLVED), flag removed from the image, `$ORIGIN` RUNPATH, socat `chdir=`,
  session cap and idle timeout, hardened Compose template, `.dockerignore` template.
- Makefile template: correct Full/Partial RELRO flags for Ubuntu 24.04,
  `check-loader`, conditional strip, no `ldd`.
- Scripts: fail-closed `validate-all.sh` and `build-all.sh`; new `check-pins.sh`,
  `pin-images.sh`, `deploy-flag.sh`, `scan-secrets.sh`; mitigation profiles.
- `tests/infra/run-tests.sh` (59 checks, benign fixture only); proposed CI
  workflows under `infrastructure/ci/` (not active).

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
