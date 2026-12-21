# XPLoitX Master Plan — v1.1

*XploitX — PWN & Binary Exploitation Lab · Prepared by Account 01 (Chief
Architect) for Accounts 02–05 · Status: Phase 0, corrected and scaffolded ·
pending approval before Challenge 01 implementation · 2026-12-20*

v1.1 supersedes v1.0 (the original Claude Doc proposal). See `CHANGELOG.md`
for exactly what changed. This file is the single consolidated reference;
`FINAL_ARCHITECTURE.md`, `CHALLENGE_SPECIFICATIONS.md`,
`TEAM_RESPONSIBILITY_MATRIX.md`, `DEVELOPMENT_ROADMAP.md`,
`GITHUB_SETUP_GUIDE.md`, and `PHASE_0_APPROVAL_REPORT.md` are the focused
deep-dives behind each section below.

## 1. Final Project Architecture

- **Repository:** `xploitx-pwn-collection`.
- **Development environment:** BlackArch Linux (GDB+pwndbg, Ghidra,
  ROPgadget, checksec).
- **Binary/Docker target environment:** Ubuntu 24.04 LTS (glibc 2.39, GCC
  13), pinned by digest — kept separate from the rolling-release dev host so
  gadget offsets and glibc hardening behavior never drift.
- **Flag format:** `XPLOITX{<challenge-slug>_<8-hex-random>}`.
- **Port allocation:** `1337x` — CASCADE 13371, GADGETSMITH 13372, ECHO
  CHAMBER 13373, PHANTOM ALLOCATOR 13374, GHOST LINKER 13375.
- **Debugger standard:** GDB + pwndbg, for consistency across independent
  review and QA.
- **Docker/libc pipeline (corrected this round):** build stage compiles the
  binary; the matching `libc.so.6` + `ld-linux-x86-64.so.2` are extracted
  from that same image; `patchelf` repoints the binary's interpreter at the
  bundled loader; the same three files are used locally, in the download,
  and in the deployed container — see `FINAL_ARCHITECTURE.md` for the full
  pipeline.

## 2. Five Challenge Specifications

### Roster

| # | Name | Category | Primary Vuln Class | Core Technique |
|---|---|---|---|---|
| 1 | CASCADE | Stack Exploitation | Stack buffer overflow | Canary + libc leak → `ret2libc` |
| 2 | GADGETSMITH | ROP | Stack overflow, full mitigations | PIE+libc leak → ROP chain (`ret2csu` **unverified**) |
| 3 | ECHO CHAMBER | Format String | Uncontrolled format string | Read+write primitives → GOT overwrite |
| 4 | PHANTOM ALLOCATOR | Heap Exploitation | UAF / double-free | Tcache poisoning → function-pointer-table overwrite (**corrected**) |
| 5 | GHOST LINKER | Advanced ELF / RE | Hidden logic + secondary write bug | Static RE → GOT overwrite to hidden path |

### Mitigation Matrix

| Challenge | Canary | NX | PIE | RELRO | Stripped |
|---|---|---|---|---|---|
| CASCADE | On (leak req'd) | On | Off | Partial | No |
| GADGETSMITH | On (leak req'd) | On | On | Full | No |
| ECHO CHAMBER | Off | On | On | Partial (deliberate) | No |
| PHANTOM ALLOCATOR | On | On | On | **Full** (corrected) | Partial |
| GHOST LINKER | On | On | On | Partial | Yes (core logic) |

### Corrections applied this round

- **Challenge 04 (fixed):** Full RELRO is incompatible with a GOT-overwrite
  win path. Retargeted the tcache-poisoning write at a `.data` function-
  pointer dispatch table (menu commands), which RELRO does not cover — Full
  RELRO retained, conflict resolved.
- **Challenge 01 (specified):** canary leaks via an explicit-length echo of
  a "session banner" feature, before the vulnerable read — never a
  NUL-terminated leak, since glibc canaries have a null first byte.
- **Challenge 02 (flagged, not resolved):** the `ret2csu` gadget sequence is
  *assumed*, not confirmed. Verification step added for Phase 2:
  `ROPgadget --binary <release-binary> | grep -iE "pop r(1[2-5]|bx|bp)"`
  right after the first compile, with a fallback plan if absent. This
  genuinely can't be closed before a real binary exists.
- **Docker (specified):** full libc/loader reproducibility pipeline — see §1.

Full per-challenge write-ups (vulnerability, path, learning objectives,
difficulty rationale) are in `CHALLENGE_SPECIFICATIONS.md`.

## 3. Technical Dependencies

**Dev toolchain (BlackArch):** GDB + pwndbg, Ghidra, ROPgadget, checksec,
pwntools (`pip install pwntools --break-system-packages`), patchelf,
pwninit, binutils (objdump/readelf/nm/strings/file).

**Build/target toolchain:** Ubuntu 24.04 LTS, GCC 13, socat, the exact
`libc.so.6` + `ld-linux-x86-64.so.2` from that same pinned image.

**Per-challenge runtime dependencies:** none beyond glibc and the binary
itself.

**Version-pinning discipline:** every Dockerfile pins the base image by
digest; every challenge README records `ldd --version` from its own build
stage; every `exploit/` directory records its pinned pwntools version.

## 4. Compilation Standards

| Control | Flag |
|---|---|
| Canary | `-fstack-protector-all` / `-fno-stack-protector` |
| PIE | `-pie -fPIE` / `-no-pie -fno-PIE` |
| RELRO | `-Wl,-z,relro,-z,now` (full) / `-Wl,-z,relro` (partial) / `-Wl,-z,norelro` |
| Stripping | `strip --strip-all` on the release build only; `-g` debug build kept internally |

`make debug` / `make release` per challenge (see
`infrastructure/docker/Makefile.template`); compile inside the Docker build
stage, never on the BlackArch host; ship the exact libc/loader with the
release binary, patched via `patchelf`/`pwninit`.

## 5. Docker Standards

Hardened multi-stage pattern (`# syntax=docker/dockerfile:1`, named stages,
numeric-UID non-root user, `--chown` on COPY, BuildKit apt cache mounts
instead of `rm -rf /var/lib/apt/lists/*`, `EXPOSE` + OCI labels) — full
template in `infrastructure/docker/Dockerfile.template`.

Compose: `read_only: true`, `tmpfs: [/tmp]`, `no-new-privileges`,
`cap_drop: [ALL]`, `pids_limit`, `mem_limit`, `cpus` caps, `restart:
unless-stopped`. Named `docker-compose.yml` per this project's established
convention (`compose.yaml` is the modern Compose-v2 canonical name, noted as
an option, not a change made unilaterally). Loopback-bound for local
testing; widened for actual competition deployment, since reachability is
the point once a challenge is live. Full template in
`infrastructure/docker/docker-compose.template.yml`.

Flag handling: the service runs as the same unprivileged user that owns the
0400 flag file. No SUID needed for any of these five.

## 6. Repository Structure

```
xploitx-pwn-collection/
├── README.md, LICENSE, SECURITY.md, CONTRIBUTING.md, TEAM.md, CHANGELOG.md
├── XPLoitX_MASTER_PLAN_v1.1.md, FINAL_ARCHITECTURE.md,
│   TEAM_RESPONSIBILITY_MATRIX.md, CHALLENGE_SPECIFICATIONS.md,
│   DEVELOPMENT_ROADMAP.md, GITHUB_SETUP_GUIDE.md, PHASE_0_APPROVAL_REPORT.md
├── docs/                 (stubs today — architecture.md, challenge-design.md,
│                           coding-standards.md, deployment-guide.md,
│                           release-checklist.md)
├── challenges/01-stack .. 05-advanced-elf/
│   └── challenge/, exploit/, hints/, solution/, README.md  (all unimplemented)
├── infrastructure/docker/ (Dockerfile.template, docker-compose.template.yml,
│                           Makefile.template)
├── infrastructure/deployment/
├── scripts/build-all.sh, validate-all.sh
├── reports/validation/
└── .github/ISSUE_TEMPLATE/challenge-epic.md, PULL_REQUEST_TEMPLATE.md
```

Official flags and `solution/` content stay out of participant-facing
distributions (see `.gitignore`, `SECURITY.md`).

## 7. Account-wise Responsibilities

| Role | Account | Owns |
|---|---|---|
| Chief Architect and Integration | 01 (this session) | Specs, coordination, integration, final approval |
| PWN Engineer | 02 | Stack, ROP, Format String, Heap implementation |
| Infrastructure Engineer | 03 | Docker, CI/CD, repo structure, docs, RE support — no exploit work |
| QA and Exploit Verification | 04 | Running/confirming exploits, QA reports |
| Independent Security Auditor | 05 | Independent review, final release sign-off |

**Per-challenge ownership:** 01 CASCADE → Acct 02. 02 GADGETSMITH → Acct 02.
03 ECHO CHAMBER → Acct 01 coordinates, Acct 02 implements. 04 PHANTOM
ALLOCATOR → Acct 01 coordinates, Acct 02 implements. 05 GHOST LINKER → Acct
01 coordinates, Acct 03 assists with RE. Accounts 04/05 independently review
all five.

Workload note: Account 02 carries implementation on all five challenges —
flagged in `PHASE_0_APPROVAL_REPORT.md`, not a blocker.

Handoff block and branch/PR conventions: `TEAM_RESPONSIBILITY_MATRIX.md`.

## 8. Challenge Development Sequence

| Phase | Scope | Gate |
|---|---|---|
| 0 (current) | Architecture + specs + corrections + scaffolding | **Your approval** |
| 1 | CASCADE | Approval before Phase 2 |
| 2 | GADGETSMITH (+ `ret2csu` verification) | Approval before Phase 3 |
| 3 | ECHO CHAMBER | Approval before Phase 4 |
| 4 | PHANTOM ALLOCATOR | Approval before Phase 5 |
| 5 | GHOST LINKER | Approval before Phase 6 |
| 6 | Full-collection integration, docs pass, release tag | Final release approval |

One challenge in flight at a time.

## 9. Testing and Verification Criteria

1. Build + `checksec` → confirm binary properties match §2's matrix.
2. Local exploit dev against the raw binary + matching libc.
3. Docker build test.
4. Remote test → `solve.py` against the running container; confirm the flag.
5. Negative/unintended-path review.
6. Resource-limit test.
7. Independent review (Account 04) + QA sign-off (Account 05).

QA report template → `reports/validation/`:

```
# QA Report — Challenge 0X: <name>
Build: <commit hash>, image: <tag>
checksec output: [paste]
Local exploit: PASS / FAIL / NOT TESTED — [transcript or reason]
Docker exploit: PASS / FAIL / NOT TESTED — [transcript or reason]
Resource limits: PASS / FAIL
Unintended-solution review: [notes]
Sign-off: APPROVED / BLOCKED (reason)
```

No challenge is marked READY without one of these, and every
`NOT TESTED` is stated explicitly, never implied as passing.

## 10. Current Decisions and Unresolved Questions

**Resolved this round:** OS/glibc baseline (Ubuntu 24.04), dev OS
(BlackArch), flag format, challenge names, build order, debugger standard,
Challenge 04's mitigation conflict, Challenge 01's canary mechanism, the
Docker/libc pipeline, team assignments, per-challenge ownership, repository
scaffolding.

**Still open:**
- [ ] Challenge 02's `ret2csu` gadget availability — genuinely unverifiable
  before compilation; deferred to Phase 2 with a documented fallback. This
  is the one item in `PHASE_0_APPROVAL_REPORT.md`'s checklist not marked
  fully clean.
- [ ] Account 02's workload concentration across all five challenges — worth
  a second look, not a blocker.

**Known limitation:** nothing in this document has been compiled, run, or
tested. Every mitigation/gadget/glibc-behavior claim is a design-time
prediction, verified only once each challenge is actually built in its own
phase.
