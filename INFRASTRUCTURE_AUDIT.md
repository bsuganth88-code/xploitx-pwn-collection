# Infrastructure Audit

Scope: infrastructure only (Docker templates, build/validate scripts, flag handling, CI).
Not touched: challenge sources, vulnerability design, exploit scripts. The repository is a Phase 0 scaffold, so the audited
artifacts are the templates in `infrastructure/docker/`, `scripts/`, `.gitignore` and the architecture documents.
No challenge Dockerfile exists yet.

Related: [DOCKER_REMEDIATION.md](DOCKER_REMEDIATION.md) · [FLAG_MANAGEMENT.md](FLAG_MANAGEMENT.md) · [CI_CD_PLAN.md](CI_CD_PLAN.md)

## Baseline and relationship to v1.2

I audited the v1.1 scaffold. While this work was in progress, PR #1 (Phase 0 v1.2 remediation by Account 01) merged into `main` and
changed the same files. I reviewed it and merged it into this branch rather than overwriting it:

| v1.2 decision (PR #1) | This PR |
|---|---|
| Absolute interpreter `/home/ctf/ld.so.2`, RUNPATH `/home/ctf` | **Kept.** Added `RUNTIME_DIR`, `make check-loader` and tests. |
| Digest placeholder `sha256:<RESOLVE_AND_PIN_AT_BUILD_TIME>` | **Filled in** from Docker's official published metadata (INF-01). Added lockfile, `check-pins.sh`, `pin-images.sh`; the placeholder form still fails a build and the strict check. |
| Flag via Compose secret at `/home/ctf/flag.txt`, `secrets/flag.txt` gitignored, `secrets/flag.txt.example` committed | **Kept.** Added `deploy-flag.sh`, `scan-secrets.sh`; `.gitignore` reworked so the `.example` can stay tracked. |
| `validate-all.sh`: required tools up front, no `|| true` | **Extended** (see INF-04). My version replaces the file. |
| Compose `secrets: mode: 0400` (also in `XPLoitX_MASTER_PLAN_v1.2.md`) | **Removed.** Docker's [Compose reference](https://docs.docker.com/reference/compose-file/container-spec.md) says `uid`/`gid`/`mode` are silently ignored for `file:` secrets, so it never took effect. Access is set by the host file (0444 in a 0700 directory). |

Docs by both authors coexist: `DOCKER_REMEDIATION_NOTES.md` / `FLAG_MANAGEMENT_POLICY.md` (v1.2, policy and rationale) and
`DOCKER_REMEDIATION.md` / `FLAG_MANAGEMENT.md` (this PR: verification, tooling, operations).

## How to read the evidence labels

| Label | Meaning |
|---|---|
| **EXECUTED** | I ran it in this session and observed the result. |
| **STATIC** | Found or concluded by reading files. Not run. |
| **NOT RUN** | Written, but never executed. Same as `NOT TESTED` in `QA_REQUIREMENTS.md`; it must not be treated as passing. |
| **BLOCKED** | Could not be obtained at all (the term `QA_REQUIREMENTS.md` uses). Nothing is left in this state. |

Test environment: Ubuntu 24.04.5, gcc 13.3.0, checksec 2.6.0, patchelf (PyPI build), shellcheck, actionlint, yamllint, socat,
Docker CLI 29.10.1 with Compose 5.8.1, running as root. There was **no Docker daemon**, and the **registry was unreachable** from the shell (network policy).

## Status of the six requested items

| # | Item | Status |
|---|---|---|
| 1 | Pin Ubuntu images by verified digest | **Done, verified against published metadata only.** Both stages use `ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09`. It has **not** been pulled or built (NOT RUN). |
| 2 | Correct ELF loader path, direct execution works | **Done and EXECUTED natively**: with the fixture staged at `/home/ctf`, direct execution works from different working directories. Not tested inside a container. |
| 3 | Deploy-time flag injection | **Done.** Script behaviour EXECUTED (tests). The container mount of the flag file is NOT RUN. |
| 4 | `validate-all.sh` cannot silently pass | **Done and EXECUTED** (tests). Its `--docker` stage is NOT RUN. |
| 5 | Compose isolation review | **Done.** Rendered and schema-validated (EXECUTED). Runtime enforcement NOT RUN. |
| 6 | GitHub Actions CI proposal | **Proposed only.** Workflows linted with actionlint and yamllint (EXECUTED); never run on GitHub. |

## Tests actually executed

| What | Result |
|---|---|
| Digest cross-check | The index digest in `docker-library/repo-info` (commit `5709905`, `repos/ubuntu/remote/24.04.md`, read over git) equals the one on the [Docker Hub layer page](https://hub.docker.com/layers/library/ubuntu/24.04/) for the tag. OCI image index, includes `linux/amd64`, build `noble-20261214`. |
| `tests/infra/run-tests.sh` (final run, after the merge with `main`) | **69 passed, 0 failed, 0 skipped.** Earlier runs found real defects, all fixed: `scan-secrets.sh` exited 1 on a clean repo under `set -e`; the harness's own synthetic secrets tripped the scanner. |
| Original v1.1 `validate-all.sh` on a challenge dir with **no binary** (docker stubbed) | **Exit 0.** Confirms INF-04. |
| v1.2 `validate-all.sh` on a fixture (docker stubbed) | Ran checksec on the fixture binary and exited 0. It prints checksec output but never compares it with the matrix, and its binary choice (`find -executable | head -n1`) also matches `ld.so.2`; here it happened to pick the right file. |
| Original wiring, `PT_INTERP=./ld.so.2`, run from another cwd | **Exit 127 "required file not found".** This is the v1.1 defect that v1.2 fixed by going absolute. |
| Absolute-interpreter fixture staged at `/home/ctf`, executed from `/` and `/var`, and via socat with `chdir=` | Works (native, not a container). Run outside `/home/ctf`, `./bin` exits 127 by design; the loader invocation works. |
| checksec for RELRO flag variants on Ubuntu 24.04 | `-Wl,-z,relro` alone gives **full** RELRO with PIE. Confirms INF-05. |
| `make release` / `check-loader` on a fixture, including negative cases (missing loader, wrong RUNPATH, wrong interpreter) | Build OK; negative cases fail as intended. |
| `docker compose config` on the rendered Compose template | Accepted (schema only; it does not check that the flag file exists). |
| `scripts/scan-secrets.sh --history` on this repository (including merged `main`) | 0 findings. |
| shellcheck on `scripts/*.sh`, `scripts/lib/*.sh`, the test harness; actionlint and yamllint on the proposed workflows | Clean at warning level. |

## Not executed (do not read any of these as passed)

`docker build` or `docker run` of any image · `docker compose up` · pulling the pinned digest or running `scripts/pin-images.sh` against a registry ·
flag-file readability by uid 1001 in a container · enforcement of `pids_limit`, memory, CPU, `ulimits`, read-only root, `noexec` tmpfs ·
the healthcheck · the setuid strip · the image really running as non-root · the host egress filter · `validate-all.sh --docker` ·
hadolint · gitleaks · any GitHub Actions run · socat `max-children` and `-T` limits under load.

## Findings

Severity is my judgement of impact on a deployed CTF. "State on `main` v1.2" shows what the merged remediation already covered.

| ID | Sev | Evidence | Finding | State on v1.2 | Fix in this PR |
|---|---|---|---|---|---|
| INF-01 | High | STATIC | `FROM ubuntu:24.04` is a mutable tag. `# syntax=docker/dockerfile:1` pulls a second floating image at build time. | Placeholder added; digest unresolved; `# syntax=` still floating. | Digest pinned in both stages (provenance in `image-digests.lock`), `check-pins.sh` (fails on placeholder, mismatch, floating syntax), `pin-images.sh`, syntax line removed. |
| INF-02 | High | EXECUTED | Relative `PT_INTERP` made the binary start only from the bundle directory (exit 127 elsewhere). | Fixed (absolute path). | Kept; `check-loader`, `RUNTIME_DIR`, loader/libc extracted without executing the binary (no `ldd`), tests. |
| INF-03 | High | STATIC | `COPY flag.txt` baked the flag into an image layer; `challenge/flag.txt` was not gitignored. | Fixed (Compose secret, ignore rules). | `deploy-flag.sh`, `.dockerignore` template, `scan-secrets.sh`, validate checks that no Dockerfile COPYs a flag. |
| INF-04 | High | EXECUTED | `validate-all.sh` failed open (glob inside `[ -f ]`, `|| true`, no binary check). | Partly fixed (tool check, binary required). Still no matrix comparison, no loader check, fragile binary selection, silent success on an empty set. | Rewritten; every row of the table in DOCKER_REMEDIATION.md section 6. |
| INF-05 | Medium | EXECUTED | Makefile says `-Wl,-z,relro` is Partial RELRO. On Ubuntu 24.04 with PIE it is **Full**, which would silently break the PIE + Partial-RELRO challenges. | Not addressed. | Template spells out `-z now` / `-z lazy`; profile check enforces the matrix. |
| INF-06 | Medium | STATIC | `release` always strips (contradicts "Stripped: No" for three challenges), keeps `-g`, uses `ldd`, which executes the binary. | Not addressed. | `STRIP` variable, `-g` only in `debug`, extraction with `readelf` and `gcc -print-file-name`. |
| INF-07 | Medium | STATIC | Compose: no `user`, no `core: 0` ulimit (crash dumps go to the **host's** `core_pattern` handler), tmpfs not `noexec`, no swap cap, no log rotation, no healthcheck, no `init`, default inter-container traffic, unrestricted egress. | Not addressed. | Added (runtime NOT RUN). Egress remains a documented host-level step. |
| INF-08 | Medium | STATIC | `socat ...,fork` has no session cap and no idle timeout. | Not addressed. | `max-children=16`, `-T 60` (NOT RUN under load). |
| INF-09 | Medium | STATIC | `apt-get install` without version pins or an archive snapshot: digest pinning alone does not make the build reproducible. | Not addressed. | **Recommendation only.** |
| INF-10 | Low | STATIC | Runtime image keeps setuid binaries. | Not addressed. | `chmod a-s` pass (NOT RUN); `no-new-privileges` already mitigates. |
| INF-11 | Low | STATIC | `FINAL_ARCHITECTURE.md` shows `XPLOITX{c4sc4d3_f7a9c2b1}`: production format, real challenge slug. | Present. | Treated as burned: reserved, allowlisted for docs, refused in production. Docs not edited. |
| INF-12 | Info | STATIC | `build-all.sh` exited 0 when it built nothing. | Present. | Fails closed unless `XPLOITX_ALLOW_EMPTY=1`. |
| INF-13 | Medium | STATIC | No CI, although `GITHUB_SETUP_GUIDE.md` makes branch protection depend on status checks. | Present. | Proposed workflows (`CI_CD_PLAN.md`). |

## Consequence of the absolute interpreter (decision already taken in v1.2)

The participant bundle and the container run the **same** patched binary, which is why an absolute path does not break byte-identity.
The cost is on the player's side: outside a container `./bin` cannot find `/home/ctf/ld.so.2` and exits 127. Players must use the loader
(`./ld.so.2 --library-path . ./bin`, i.e. `make run-local`) or pwninit, and each challenge README must say so (as `DOCKER_REMEDIATION_NOTES.md` already requires).
A relative path would let players run `./bin` from the bundle directory but makes the container depend on the working directory.
I tested the absolute design and recommend keeping it. If pwntools scripts are meant to run `process('./bin')` locally, the exploit
harness must launch through the loader.

## Not implemented (recommendations)

- **Confirm the digest on first pull (INF-01):** on a machine with registry access run `docker build` (or `scripts/pin-images.sh --dry-run`). If the tag has moved since 2026-12-22, `--dry-run` shows a newer digest; re-pin only deliberately.
- **Reproducible apt (INF-09):** install from a dated archive snapshot or pin package versions. I could not verify a snapshot host from here.
- **Egress filtering:** Compose alone cannot do it for published ports; use the host rule in DOCKER_REMEDIATION.md (untested).
- **Participant bundle target** (`make dist` that can never include `secrets/`, per `FLAG_MANAGEMENT_POLICY.md` packaging requirement), and a per-challenge bundle checksum.
- **Project instructions** show `flag.txt` at each challenge root. The deploy-time flag lives in `challenge/secrets/`; nothing named `flag.txt` should be tracked.
- A hard per-session lifetime cap (socat plus `timeout`) was left out because I could not test it in a container.
