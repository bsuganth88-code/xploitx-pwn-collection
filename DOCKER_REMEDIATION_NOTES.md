# Docker Remediation Notes

Phase 0 audit, 2026-12-21. Covers two corrections to `infrastructure/docker/`
and `FINAL_ARCHITECTURE.md`'s Docker/libc pipeline.

## 1. Dynamic loader (PT_INTERP) path

**Problem:** the v1.1 Makefile set the binary's interpreter with
`patchelf --set-interpreter ./ld.so.2 --set-rpath . <binary>` — a *relative*
path. When the kernel's `execve()` processes an ELF binary directly (which
is exactly what the Dockerfile's `CMD ["socat", ..., "EXEC:/home/ctf/
<binary>"]` triggers), it reads the PT_INTERP string and resolves it against
the **current working directory of the process doing the exec at that
moment** — not the binary's own location, and not necessarily
`/home/ctf`. Whether `./ld.so.2` resolves correctly in that context depends
on CWD at the time socat execs the binary, which is not something this
pipeline controls or guarantees. That's the unreliability flagged in the
audit.

**Fix:** `patchelf --set-interpreter /home/ctf/ld.so.2 --set-rpath
/home/ctf <binary>` — an absolute path matching the Dockerfile's `WORKDIR
/home/ctf`, where the loader is actually placed. Direct kernel execution
(socat's `EXEC:`) is now reliable regardless of the exec'ing process's CWD.

**Why this doesn't break local testing:** the canonical way to run the
binary outside the container was already (and remains) to invoke the loader
directly — `./ld.so.2 --library-path . ./<binary>` (see `make run-local`).
That invocation makes `ld.so.2` itself the executed program; the kernel
never reads the target binary's PT_INTERP at all in that path, so the
baked-in absolute `/home/ctf/...` string is simply irrelevant locally. What
this means in practice: a player who tries `./binary` directly on their own
machine, without the loader invocation, should not expect it to find an
interpreter that only exists inside the container — that's expected and
should be stated plainly in each challenge's README once implemented, not
treated as a bug.

## 2. Immutable base image digests

**Problem:** both Dockerfile stages used `FROM ubuntu:24.04` — a tag. Tags
are mutable pointers: Canonical can repoint `ubuntu:24.04` at a new image
(e.g., for a security patch) at any time, meaning two builds of the
*identical* Dockerfile, run at different times, can pull *different* images
with a different glibc build. That directly undermines the reproducibility
guarantee the whole libc/loader pipeline exists to provide — if the build
stage's glibc isn't pinned, "the same three files everywhere" (local,
Docker, participant download) stops being true across rebuilds.

**Fix:** both stages now read `FROM ubuntu:24.04@sha256:<RESOLVE_AND_PIN_AT_
BUILD_TIME>`. The digest is a placeholder, deliberately — this session has
no Docker/registry access to resolve a real one, and guessing a sha256 value
and presenting it as real would be a fabrication, not a fix. To resolve it
for real, on a machine with Docker:

```bash
docker pull ubuntu:24.04
docker inspect --format='{{index .RepoDigests 0}}' ubuntu:24.04
```

Paste the resulting `ubuntu:24.04@sha256:...` into both `FROM` lines before
the first real build (Phase 1), and re-pin deliberately (not automatically)
whenever you intend to move to a newer base image — never let it drift
silently.

**Update 2026-12-22 (infrastructure PR):** both template `FROM` lines are now
pinned. The value and where it was read from are in
`infrastructure/docker/image-digests.lock`; it has not yet been pulled or
built. Re-pin with `scripts/pin-images.sh`. See `DOCKER_REMEDIATION.md`.

## Not covered here

Flag handling (no longer part of the image at all) is in
`FLAG_MANAGEMENT_POLICY.md`. Validation script fail-closed behavior is in
`QA_REQUIREMENTS.md`.
