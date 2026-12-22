# Infrastructure Audit

Scope: infrastructure only (Docker templates, build/validate scripts, flag handling, CI).
Not touched: challenge sources, vulnerability design, exploit scripts. The repository is a Phase 0
scaffold, so the audited artifacts are the templates in `infrastructure/docker/`, `scripts/`,
`.gitignore` and the architecture documents. No challenge Dockerfile exists yet.

Related: [DOCKER_REMEDIATION.md](DOCKER_REMEDIATION.md) · [FLAG_MANAGEMENT.md](FLAG_MANAGEMENT.md) · [CI_CD_PLAN.md](CI_CD_PLAN.md)

## How to read the evidence labels

| Label | Meaning |
|---|---|
| **EXECUTED** | I ran it in this session and observed the result (output summarised below). |
| **STATIC** | Found or concluded by reading files. Not run. |
| **NOT RUN** | Written, but never executed. It must not be treated as passing. |

Test environment: Ubuntu 24.04.5, gcc 13.3.0, checksec 2.6.0, patchelf (PyPI build), shellcheck,
actionlint, yamllint, socat, Docker CLI 29.10.1 with Compose 5.8.1. There was **no Docker daemon** and **Docker Hub was
unreachable** (network policy refused `registry-1.docker.io`).

## Status of the six requested items

| # | Item | Status |
|---|---|---|
| 1 | Pin Ubuntu images by verified digest | **NOT DONE: blocked.** No registry access, so no digest could be resolved or verified, and none was guessed. The tooling and fail-closed guards are in place; the digest still has to be resolved once (`scripts/pin-images.sh`). |
| 2 | Correct ELF loader path, direct execution works | **Done and EXECUTED natively** on a benign fixture. Not tested inside a container. One design trade-off is explained below. |
| 3 | Deploy-time flag injection | **Done.** Script behaviour EXECUTED (tests). Container mount of the flag file NOT RUN. |
| 4 | `validate-all.sh` cannot silently pass | **Done and EXECUTED** (tests). Its `--docker` stage is NOT RUN. |
| 5 | Compose isolation review | **Done.** Rendered and schema-validated (EXECUTED). Runtime enforcement NOT RUN. |
| 6 | GitHub Actions CI proposal | **Proposed only.** Workflows linted with actionlint and yamllint (EXECUTED); never run on GitHub. |

## Tests actually executed

| What | Result |
|---|---|
| `tests/infra/run-tests.sh` (final run) | **59 passed, 0 failed, 0 skipped.** The first run had 5 failures, all fixed: a real bug in `scan-secrets.sh` (it exited 1 on a clean repo under `set -e`) and one wrong test expectation. |
| Original `validate-all.sh` against a challenge dir with **no binary** (docker stubbed) | **Exit 0.** Confirms finding INF-04. |
| Template `Makefile` on a benign fixture: build, `check-loader`, negative cases (missing loader, wrong RUNPATH) | Build OK; both negative cases fail as intended. |
| Direct execution with the original template wiring from another cwd | **Exit 127 "required file not found".** Confirms INF-02. |
| checksec for RELRO flag variants on Ubuntu 24.04 | `-Wl,-z,relro` alone gives **full** RELRO for PIE. Confirms INF-05. |
| `docker compose config` on the rendered Compose template | Accepted (schema only). |
| Native `socat ... EXEC:...,chdir=` smoke test with the fixture | Binary started and echoed. This is not a container test. |
| `scripts/scan-secrets.sh --history` on this repository | 0 findings across all commits. |
| `shellcheck` on `scripts/*.sh`, `scripts/lib/*.sh`; `actionlint` and `yamllint` on the proposed workflows | Clean. The test harness has only info-level style notes. |

## Not executed (do not read any of these as passed)

`docker build` or `docker run` of any image · `docker compose up` · registry digest resolution
(`scripts/pin-images.sh` resolve step) · bind-mounted flag readability by uid 1001 · enforcement of
`pids_limit`, memory, CPU, `ulimits`, read-only root, `noexec` tmpfs · the healthcheck · the setuid strip ·
the image really running as non-root · the host egress filter · `validate-all.sh --docker` · hadolint ·
gitleaks · any GitHub Actions run · socat `max-children` and `-T` limits under load.

## Findings

Severity is my judgement of impact on a deployed CTF. "Fix" says what this PR does.

| ID | Sev | Evidence | Finding | Fix in this PR |
|---|---|---|---|---|
| INF-01 | High | STATIC | `FROM ubuntu:24.04` is a mutable tag, so a rebuild can change libc or loader under the exploits. `# syntax=docker/dockerfile:1` pulls a second floating image at build time. | Digest placeholder that breaks `docker build`, lockfile, `check-pins.sh`, `pin-images.sh`; syntax line removed. **Digest itself unresolved.** |
| INF-02 | High | EXECUTED | `patchelf --set-interpreter ./ld.so.2` makes the binary start only when the cwd holds `ld.so.2` (exit 127 otherwise). The container worked by accident (socat inherits `WORKDIR`). RPATH `.` is also cwd-relative. | RUNPATH `$ORIGIN`; socat `chdir=`; `make check-loader`; loader and libc extracted without executing the binary. |
| INF-03 | High | STATIC | `COPY flag.txt` bakes the flag into an image layer. `.gitignore` covered only `**/solution/flag.txt`, so `challenge/flag.txt` (the layout in the project docs) was committable. No `.dockerignore`. | Flag removed from the image; `secrets/` deploy-time file; `.gitignore`, `.dockerignore` template, `deploy-flag.sh`, `scan-secrets.sh`. |
| INF-04 | High | EXECUTED | `validate-all.sh` fails open: `[ -f "$dir"/*[!.]* ]` gets several arguments, errors, and `2>/dev/null` hides it, so checksec never runs. checksec also had `|| true`, no check that a binary exists, and a missing checksec was skipped silently. | Rewritten: fail-closed on every path (see DOCKER_REMEDIATION.md). |
| INF-05 | Medium | EXECUTED | The Makefile template says `-Wl,-z,relro` gives Partial RELRO. On Ubuntu 24.04 with PIE it gives **Full**, which would silently break the two PIE + Partial RELRO challenges in the matrix. | Template now spells out `-z now` / `-z lazy`; profile check enforces the matrix. |
| INF-06 | Medium | STATIC | `release` unconditionally ran `strip --strip-all`, contradicting "Stripped: No" for three challenges, and kept `-g`. It also used `ldd`, which executes the binary. | `STRIP` variable, `-g` only in `debug`, extraction via `readelf` and `gcc -print-file-name`. |
| INF-07 | Medium | STATIC | Compose: no explicit `user`, no `ulimits core:0` (crash dumps go to the **host's** `core_pattern` handler), tmpfs not `noexec`, no swap cap, no log rotation, no healthcheck, no `init`, default inter-container traffic, unrestricted egress. | Added (runtime NOT RUN). Egress remains a documented host-level step. |
| INF-08 | Medium | STATIC | `socat ...,fork` has no session cap and no idle timeout, so a few idle connections exhaust the PID limit. | `max-children=16`, `-T 60`. Behaviour under load NOT RUN. |
| INF-09 | Medium | STATIC | `apt-get install` without version pins or an archive snapshot: base digest pinning does not make the build reproducible. | **Recommendation only** (not implemented, see below). |
| INF-10 | Low | STATIC | Runtime image keeps setuid binaries. | `chmod a-s` pass (NOT RUN); `no-new-privileges` already mitigates. |
| INF-11 | Low | STATIC | `FINAL_ARCHITECTURE.md` shows `XPLOITX{c4sc4d3_f7a9c2b1}`: a production-format flag for a real challenge slug. | Treated as burned: reserved, allowlisted for documentation, refused in production. Docs not edited. |
| INF-12 | Info | STATIC | `build-all.sh` exited 0 when it built nothing. | Fails closed unless `XPLOITX_ALLOW_EMPTY=1`. |
| INF-13 | Medium | STATIC | No CI exists, although `GITHUB_SETUP_GUIDE.md` makes branch protection depend on status checks. | Proposed workflows (`CI_CD_PLAN.md`). |

## Design decision for you: relative loader path

`PT_INTERP` cannot contain `$ORIGIN`. Two ways to make "direct execution" robust:

1. **Chosen:** keep `./ld.so.2` and guarantee the cwd (WORKDIR + `chdir=`). The participant bundle and the deployed binary stay
   byte-identical, as `FINAL_ARCHITECTURE.md` requires. Cost: players must run from the bundle directory (the usual pwninit convention).
2. Absolute path (`/home/ctf/ld.so.2`) in the container. Works from any cwd, but it is a *different* binary from the one players
   get, because the interpreter string length changes the ELF layout. Offsets could diverge. I did not do this.

## Not implemented (recommendations)

- **Resolve digests (INF-01):** run `scripts/pin-images.sh` on a machine with registry access, or the proposed `pin-digests` workflow, then compare with a second source.
- **Reproducible apt (INF-09):** install from a dated archive snapshot or pin package versions. I did not verify a snapshot host from here.
- **Egress filtering:** a Compose-only solution does not exist for published ports; use the host rule in DOCKER_REMEDIATION.md (untested).
- **Participant bundle target** (`make dist` that can never include `secrets/`), and a per-challenge bundle checksum.
- **Update the project instructions:** they show `flag.txt` at the challenge root. Under this PR the flag lives in `challenge/secrets/` and must not be committed.
- A hard per-session lifetime cap (socat plus `timeout`) was left out because I could not test it in a container.
