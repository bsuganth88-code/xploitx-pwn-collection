# Final Architecture

Status: Approved, Phase 0 (2026-12-20)

## Platform split

- **Development/analysis environment:** BlackArch Linux — GDB + pwndbg (the
  project standard; GEF is a fine personal substitute, but paste pwndbg-
  formatted output into Issues/PRs so reviewers aren't translating between
  two tools), Ghidra, ROPgadget, checksec, static/dynamic analysis.
- **Binary/Docker target environment:** Ubuntu 24.04 LTS "Noble Numbat"
  (glibc 2.39, GCC 13), pinned by image digest at build time — not by tag.

This is deliberately *not* BlackArch. BlackArch is rolling-release, so gadget
offsets, libc symbol layout, and glibc hardening behavior would drift under
you between builds. The challenge binary, its Docker image, and the libc/
loader handed to players must all come from one pinned, versioned distro.

## Flag format

`XPLOITX{<challenge-slug>_<8-hex-random>}` — e.g. `XPLOITX{c4sc4d3_f7a9c2b1}`.

## Port allocation

`1337x` range — CASCADE `13371`, GADGETSMITH `13372`, ECHO CHAMBER `13373`,
PHANTOM ALLOCATOR `13374`, GHOST LINKER `13375`.

## Debugger standard

GDB + pwndbg for all accounts, to keep command syntax and pasted output
consistent across independent review (Account 05) and QA (Account 04).

## Design philosophy: per-challenge mitigation profiles

Canary/NX/PIE/RELRO are set per challenge to isolate a specific skill (full
matrix in `CHALLENGE_SPECIFICATIONS.md`) rather than uniformly maxed out. NX
stays on everywhere regardless — disabling it would make the binaries
non-representative of real hardened software.

## Docker/libc reproducibility pipeline (corrected in this revision)

Flagged in Phase 0 review as underspecified. Full pipeline:

1. Each challenge's Dockerfile build stage compiles the release binary
   against the pinned Ubuntu 24.04 toolchain.
2. From that *same* build-stage image, extract `libc.so.6` and the dynamic
   loader (`ld-linux-x86-64.so.2`, copied in as `ld.so.2`).
3. `patchelf --set-interpreter ./ld.so.2 --set-rpath . <binary>` rewrites the
   binary to use the bundled loader instead of the host's.
4. These three files (binary, `libc.so.6`, `ld.so.2`) are:
   - the exact files zipped into the participant download,
   - the exact files `COPY`'d into the runtime Docker stage, and
   - what `make run-local` (see `infrastructure/docker/Makefile.template`)
     uses to run the binary identically outside Docker:
     `./ld.so.2 --library-path . ./<binary>`.
5. Because all three environments load the same three files, there is no
   possibility of an exploit working locally but failing against the
   deployed container, or vice versa.
6. `pwninit` automates steps 2–3 and is the recommended helper tool.

## Open items carried forward

None at the architecture level — OS/glibc baseline, flag format, and
debugger standard are all decided. The one still-open item lives at the
challenge-design level (Challenge 02's `ret2csu` assumption, which can only
be verified by compiling) — see `PHASE_0_APPROVAL_REPORT.md`.
