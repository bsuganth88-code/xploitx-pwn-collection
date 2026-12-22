# XPLoitX Master Plan — v1.2

*XploitX — PWN & Binary Exploitation Lab · Prepared by Account 01 (Chief
Architect) · Status: Phase 0, audited and remediated · pending approval
before Challenge 01 implementation · 2026-12-21*

v1.2 supersedes v1.1 (which superseded v1.0). See `CHANGELOG.md` for the
full history. This file is the consolidated reference; the focused
documents behind each section are `FINAL_ARCHITECTURE.md`,
`CHALLENGE_SPECIFICATIONS.md`, `TEAM_RESPONSIBILITY_MATRIX.md`,
`DEVELOPMENT_ROADMAP.md`, `GITHUB_SETUP_GUIDE.md`,
`DOCKER_REMEDIATION_NOTES.md`, `FLAG_MANAGEMENT_POLICY.md`,
`QA_REQUIREMENTS.md`, `PHASE_0_APPROVAL_REPORT.md`, and
`PHASE_0_AUDIT_REMEDIATION.md`.

## 1. Final Project Architecture

- **Repository:** `xploitx-pwn-collection`.
- **Development environment:** BlackArch Linux (GDB+pwndbg, Ghidra,
  ROPgadget, checksec).
- **Binary/Docker target environment:** Ubuntu 24.04 LTS (glibc 2.39, GCC
  13), both Dockerfile stages pinned by **image digest**, not tag (digest
  itself is a placeholder pending real Docker access — see
  `DOCKER_REMEDIATION_NOTES.md`).
- **Flag format:** `XPLOITX{<challenge-slug>_<8-hex-random>}`, generated
  with a CSPRNG.
- **Port allocation:** `1337x` — CASCADE 13371, GADGETSMITH 13372, ECHO
  CHAMBER 13373, PHANTOM ALLOCATOR 13374, GHOST LINKER 13375.
- **Debugger standard:** GDB + pwndbg.
- **Docker/libc pipeline:** build stage compiles the binary; the matching
  `libc.so.6` + `ld-linux-x86-64.so.2` are extracted from that same image;
  `patchelf` sets the interpreter to the **absolute** path
  `/home/ctf/ld.so.2` (not relative — a relative PT_INTERP is unreliable
  for the kernel's direct exec of the binary); local testing bypasses
  PT_INTERP entirely by invoking the loader directly. Full detail:
  `FINAL_ARCHITECTURE.md`, `DOCKER_REMEDIATION_NOTES.md`.
- **Flags are not part of the image.** Injected at container start via a
  Compose secret — see §5 and `FLAG_MANAGEMENT_POLICY.md`.

## 2. Five Challenge Specifications

### Roster

| # | Name | Category | Primary Vuln Class | Core Technique |
|---|---|---|---|---|
| 1 | CASCADE | Stack Exploitation | Stack buffer overflow | Canary (full 8-byte disclosure) + libc leak → `ret2libc` |
| 2 | GADGETSMITH | ROP | Stack overflow, full mitigations | PIE+libc leak → ROP chain (`ret2csu` **unverified**) |
| 3 | ECHO CHAMBER | Format String | Uncontrolled format string | Read+write primitives → GOT overwrite |
| 4 | PHANTOM ALLOCATOR | Heap Exploitation | UAF / double-free | Tcache poisoning → function-pointer-table overwrite |
| 5 | GHOST LINKER | Advanced ELF / RE | Hidden logic + secondary write bug | Static RE → GOT overwrite to hidden path |

### Mitigation Matrix (unchanged this round)

| Challenge | Canary | NX | PIE | RELRO | Stripped |
|---|---|---|---|---|---|
| CASCADE | On (full leak req'd) | On | Off | Partial | No |
| GADGETSMITH | On (leak req'd) | On | On | Full | No |
| ECHO CHAMBER | Off | On | On | Partial (deliberate) | No |
| PHANTOM ALLOCATOR | On | On | On | Full | Partial |
| GHOST LINKER | On | On | On | Partial | Yes (core logic) |

### Corrected this round

- **CASCADE (§1):** the canary-disclosure model previously only accounted
  for the known-zero low byte. Corrected: the "session banner" feature
  echoes `sizeof(handle_buf) + 8` raw bytes via a length-based write, which
  discloses all 8 canary bytes in one shot — not just the one that was
  already predictable. See `CHALLENGE_SPECIFICATIONS.md` §1 for the full
  mechanism and why stack-protector's variable reordering is what makes the
  buffer adjacent to the canary in the first place.
- **GADGETSMITH (§2):** `ret2csu` remains explicitly unverified by
  instruction — not resolved, not softened.

Full per-challenge write-ups in `CHALLENGE_SPECIFICATIONS.md`.

## 3. Technical Dependencies

Unchanged from v1.1 — dev toolchain (BlackArch: GDB+pwndbg, Ghidra,
ROPgadget, checksec, pwntools, patchelf, pwninit, binutils); build/target
toolchain (Ubuntu 24.04, GCC 13, socat, matching libc/loader); no
per-challenge runtime dependencies beyond glibc; version-pinning discipline
(digest-pinned images, recorded `ldd --version`, pinned pwntools per
challenge).

## 4. Compilation Standards

Unchanged mitigation-flag table (canary/PIE/RELRO via compiler/linker
flags, NX always on). One change: `make release`'s `patchelf` step now uses
the absolute interpreter path (§1). See
`infrastructure/docker/Makefile.template`.

## 5. Docker Standards (two corrections this round)

Hardened multi-stage pattern unchanged in structure (named stages, non-root
numeric UID, BuildKit apt cache mounts, OCI labels). Two corrections:

- **Digest-pinned `FROM` in both stages** (was tag-only) —
  `DOCKER_REMEDIATION_NOTES.md` §2.
- **Flag removed from the image entirely** — no longer `COPY`'d at build
  time. Injected at container start as a Compose secret
  (`target: /home/ctf/flag.txt`, `mode: 0400`), backed by
  `secrets/flag.txt` (real, gitignored) or `secrets/flag.txt.example`
  (fake, committed, used for local dev). Full policy:
  `FLAG_MANAGEMENT_POLICY.md`.

Templates: `infrastructure/docker/Dockerfile.template`,
`docker-compose.template.yml`, `Makefile.template`.

## 6. Repository Structure

Adds this round: `DOCKER_REMEDIATION_NOTES.md`, `FLAG_MANAGEMENT_POLICY.md`,
`QA_REQUIREMENTS.md`, `PHASE_0_AUDIT_REMEDIATION.md`,
`infrastructure/docker/secrets/flag.txt.example`. Everything else as in
v1.1's layout (`README.md` lists the current full set).

## 7. Account-wise Responsibilities (workload plan added)

Roles unchanged in headcount; scope narrowed. Account 02: vulnerability
design + `exploit/solve.py` only, all five challenges. Account 03:
Dockerization and docs on *every* challenge (not just Challenge 05's RE
assist, as in v1.1) plus CI/CD and repo structure. Relative effort
estimates and a workload/pace checkpoint after Phase 2 are new — see
`TEAM_RESPONSIBILITY_MATRIX.md` for the full table and reasoning. This
narrows what Account 02 delivers per challenge; it does not reassign who's
responsible for exploit-dev, which remains your call.

## 8. Challenge Development Sequence

Same six phases as v1.1, with one addition: an explicit workload/pace
checkpoint after Phase 2, not only at the final gate. See
`DEVELOPMENT_ROADMAP.md`.

## 9. Testing and Verification Criteria (fail-closed policy added)

Same seven-step pipeline as v1.1. New: a fail-closed policy — no mandatory
check (`checksec`, `docker build`, future additions) may be silently
skipped or soft-failed; `scripts/validate-all.sh` was rewritten to remove
its `|| true` around `checksec` and to hard-fail if required tools are
missing. Full policy and the updated QA report template:
`QA_REQUIREMENTS.md`.

## 10. Current Decisions and Unresolved Questions

**Resolved this round:** CASCADE's full canary-disclosure model, the
PT_INTERP reliability fix, the fail-closed validation policy, the flag
injection mechanism, and the Account 02/03 workload split.

**Still open:**
- [ ] `ret2csu` gadget availability (Challenge 02) — by design, can't be
  closed before compilation.
- [ ] Base-image digest resolution — needs real Docker/registry access this
  session doesn't have; command documented in
  `DOCKER_REMEDIATION_NOTES.md`.
- [ ] Workload/pace checkpoint after Phase 2 — not a blocker now, a
  scheduled decision point later.

**Known limitation, unchanged in spirit from v1.0/v1.1:** nothing in this
document has been compiled, run, or tested. Every claim about mitigations,
gadgets, or glibc behavior is a design-time prediction until a real
challenge is built.
