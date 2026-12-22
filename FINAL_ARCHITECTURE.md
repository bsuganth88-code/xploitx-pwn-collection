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

## Docker/libc reproducibility pipeline (corrected twice now)

Flagged in Phase 0 review as underspecified, then corrected further in the
Phase 0 audit (2026-12-21) — see `DOCKER_REMEDIATION_NOTES.md` for the full
before/after reasoning. Current pipeline:

1. Each challenge's Dockerfile build stage compiles the release binary
   against the pinned Ubuntu 24.04 toolchain, with **both stages' `FROM`
   pinned to an image digest, not a tag** (`ubuntu:24.04@sha256:...`) —
   tags are mutable pointers that can silently repoint to a different image
   between builds, which would break the exact-reproducibility this whole
   pipeline depends on. The digest itself is a placeholder in the templates
   (`<RESOLVE_AND_PIN_AT_BUILD_TIME>`) — resolving it requires real Docker/
   registry access this session doesn't have; see `DOCKER_REMEDIATION_NOTES.md`
   for the exact command to run.
   **Update 2026-12-22:** the templates now carry a real digest; value and
   provenance are in `infrastructure/docker/image-digests.lock`.
2. From that *same* build-stage image, extract `libc.so.6` and the dynamic
   loader (`ld-linux-x86-64.so.2`, copied in as `ld.so.2`).
3. `patchelf --set-interpreter /home/ctf/ld.so.2 --set-rpath /home/ctf
   <binary>` rewrites the binary's interpreter to an **absolute** path
   matching where the Dockerfile's `WORKDIR` actually places it. A relative
   interpreter path (what v1.1 specified) is resolved by the kernel against
   the *caller's* working directory at `execve()` time, not the binary's own
   location — unreliable for socat's direct exec of the binary in the
   container. See `DOCKER_REMEDIATION_NOTES.md` §1.
4. These three files (binary, `libc.so.6`, `ld.so.2`) are:
   - the exact files zipped into the participant download,
   - the exact files `COPY`'d into the runtime Docker stage, and
   - what `make run-local` (see `infrastructure/docker/Makefile.template`)
     uses to run the binary identically outside Docker, by invoking the
     loader directly rather than relying on the baked-in (container-
     specific) interpreter path: `./ld.so.2 --library-path . ./<binary>`.
5. Because all three environments load the same three files, there is no
   possibility of an exploit working locally but failing against the
   deployed container, or vice versa.
6. `pwninit` automates steps 2–3 and is the recommended helper tool.
7. **The flag is not part of this pipeline at all.** It is never `COPY`'d
   into the image; it arrives at container start via a Compose secret. Full
   model in `FLAG_MANAGEMENT_POLICY.md`.

## Open items carried forward

- Challenge 02's `ret2csu` assumption — still unverified, can only be
  checked by compiling (see `CHALLENGE_SPECIFICATIONS.md` §2). Deliberately
  not resolved this round either, per explicit instruction.
- The base-image digest placeholders above — resolving them is an action
  item for whoever has real Docker/registry access; this session doesn't,
  so a placeholder is left rather than a guessed value.
