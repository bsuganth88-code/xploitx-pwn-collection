# Changelog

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
