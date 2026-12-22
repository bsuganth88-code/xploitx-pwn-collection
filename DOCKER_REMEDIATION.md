# Docker Remediation

What changed in `infrastructure/docker/` and `scripts/`, why, and how it was checked.
Evidence labels (EXECUTED / STATIC / NOT RUN) are defined in [INFRASTRUCTURE_AUDIT.md](INFRASTRUCTURE_AUDIT.md).

## 1. Image pinning (INF-01): tooling done, digest NOT resolved

- `infrastructure/docker/image-digests.lock` is the single source of truth. Entry: `ubuntu:24.04 UNRESOLVED`.
- Templates use `FROM ubuntu:24.04@sha256:REPLACE_WITH_DIGEST` for **both** stages. That string is an invalid image reference, so
  `docker build` fails until it is replaced. An unpinned image cannot be built by accident.
- `scripts/check-pins.sh` (EXECUTED in tests) fails when a `FROM` has no digest or a malformed one, a digest differs from the lockfile,
  a stage references an unlisted image, or a `# syntax=` frontend is not digest-pinned. A `FROM <earlier stage>` is handled correctly.
  `--require-resolved` additionally fails while the lockfile says `UNRESOLVED`.
- `scripts/pin-images.sh` resolves the multi-arch index digest, re-resolves it by digest, requires a `linux/amd64` manifest, writes the
  lockfile and rewrites every `FROM`. **The resolve step was NOT RUN** (no registry access). The rewrite function was tested with a synthetic
  digest. After running it, compare the digest with a second source (Canonical's published image or the registry UI) before committing.
- The `# syntax=docker/dockerfile:1` line was removed: it pulls a floating frontend image from Docker Hub. BuildKit's built-in frontend supports `RUN --mount=type=cache`.

To finish this item (needs registry access):

```bash
scripts/pin-images.sh --dry-run     # resolve and verify only
scripts/pin-images.sh               # write lockfile + rewrite FROM lines
scripts/check-pins.sh --require-resolved
```

## 2. ELF loader path (INF-02): EXECUTED natively

Observed with a benign program on Ubuntu 24.04:

- Original wiring (`PT_INTERP=./ld.so.2`, RUNPATH `.`): runs in the bundle directory; from any other directory **exit 127 "required file not found"**.
- New `release` target: extracts the loader named in the binary's own `PT_INTERP` and the matching libc (without executing the binary), copies with `cp -L`
  (dereferences the `/lib64` symlink), patches to `--set-interpreter ./ld.so.2 --set-rpath '$ORIGIN'`, then runs `make check-loader`.
- `check-loader` fails unless `PT_INTERP` is exactly `./ld.so.2`, RUNPATH/RPATH is `$ORIGIN`, `ld.so.2` is executable, and
  `./ld.so.2 --list ./<bin>` resolves (`--list` does not run the program). Negative cases (missing loader, wrong RUNPATH, wrong interpreter) fail in the tests.
- Deployment cannot depend on an inherited cwd: Dockerfile `WORKDIR /home/ctf` **and** `socat ... EXEC:/home/ctf/<bin>,chdir=/home/ctf`. A native socat run
  with `chdir=` started the fixture (EXECUTED; not a container run).
- Relative interpreter trade-off: see the audit ("Design decision for you").

## 3. Build flags (INF-05, INF-06): EXECUTED

| Wanted | Flags on Ubuntu 24.04 (checksec 2.6.0) |
|---|---|
| Full RELRO | `-Wl,-z,relro,-z,now` |
| Partial RELRO | `-Wl,-z,relro,-z,lazy` (`-Wl,-z,relro` alone gives **Full** with PIE) |
| No RELRO | `-Wl,-z,norelro` |

`infrastructure/validation/mitigation-profiles.tsv` encodes the matrix from `CHALLENGE_SPECIFICATIONS.md`; `validate-all.sh` compares checksec output
with it. Rows 04 and 05 use `symbols = any` because the matrix says "Partial" and "Yes (core logic)", which checksec cannot express: tighten them once the binaries exist.

## 4. Dockerfile template

| Change | Reason |
|---|---|
| Flag not `COPY`'d | Image layers are cached, pushed and shared (INF-03) |
| `USER 1001:1001` numeric | Lets tooling prove non-root without resolving names |
| `chmod 500` binary, `555` loader, `444` libc | Minimal modes; everything owned by the unprivileged user |
| `find / -xdev -perm /6000 -type f -exec chmod a-s {} +` | Remove setuid/setgid bits (NOT RUN) |
| `libc6-dev binutils` explicit in build stage | The Makefile needs `readelf` and libc headers |
| socat `-T 60`, `max-children=16`, `chdir=` | Idle and session limits; no inherited-cwd dependency |

## 5. Compose template review

Rendered with placeholders filled and checked with `docker compose config` (schema only, EXECUTED). Everything under "enforcement" is NOT RUN.

| Area | Setting | Notes |
|---|---|---|
| Privileges | `user: "1001:1001"`, `cap_drop: [ALL]`, `no-new-privileges`, no `privileged`, no Docker socket, no host mounts except the single flag file | socat on a port above 1024 needs no capability. Default seccomp/AppArmor profiles stay on (never set `unconfined`). |
| Filesystem | `read_only: true`, `/tmp` tmpfs `noexec,nosuid,nodev,size=8m`, flag bind-mounted read-only | Challenges that need to write elsewhere must add a specific tmpfs, not drop `read_only`. |
| Resources | `pids_limit: 128`, `mem_limit` = `memswap_limit` = 256m, `cpus: 0.5`, `ulimits` `nofile` 256 and `core: 0` | `core: 0` matters in a pwn lab: core pipes are handled by the **host** `core_pattern`. `nproc` is deliberately not set (it is per-uid across the host). Values are starting points; load-test them. |
| Network | dedicated bridge, `enable_icc: "false"`, bind `127.0.0.1` by default via `BIND_ADDR` | Widening to `0.0.0.0` is an explicit env choice. |
| Operations | `init: true`, healthcheck (TCP connect, 30 s), `json-file` log rotation 10 MB × 3, `restart: unless-stopped` | The healthcheck spawns one short session per probe. |
| Flag | `secrets:` file → `/home/ctf/flag.txt` | See FLAG_MANAGEMENT.md. |

### Network: what Compose cannot do

Do not set `internal: true` on the network: to my knowledge Docker does not publish ports from internal networks, so the challenge would be unreachable
(not tested here). Outbound traffic from a published-port container is therefore restricted on the **host**. Sketch, **untested**; adapt the bridge name:

```bash
BR="br-$(docker network inspect -f '{{printf "%.12s" .Id}}' xploitx-<slug>_ctf)"
sudo iptables -I DOCKER-USER -i "$BR" ! -o "$BR" -m conntrack --ctstate NEW -j DROP
```

This drops new connections *initiated by* the container to anything outside its bridge, and leaves replies to published-port clients alone. Also verify IPv6 on the daemon.
Until this is in place, treat a compromised challenge container as able to make outbound connections.

## 6. `validate-all.sh` and `build-all.sh` (INF-04, INF-12): EXECUTED

Original defects: the `[ -f glob ]` test errored on multiple matches and hid it; checksec ran with `|| true` on a glob of every file; nothing required the binary
to exist; a missing checksec skipped silently.

| Situation | Old | New |
|---|---|---|
| Challenge dir has no binary | exit 0 (reproduced) | FAIL |
| checksec missing | skipped | exit 2 before any work |
| checksec exits non-zero / prints nothing / prints non-JSON | passed | FAIL |
| Mitigations differ from the matrix | not compared | FAIL |
| Wrong loader wiring | not checked | FAIL |
| `COPY` of a flag, `.dockerignore` missing flag/secrets entries, tracked flag path | not checked | FAIL |
| Directory with stray files but no Makefile/Dockerfile | skipped | FAIL (half-implemented) |
| Nothing to validate | exit 0 | exit 3 unless `XPLOITX_ALLOW_EMPTY=1` |
| Single-stage run (`--static` or `--docker`) | n/a | summary states which stage was **not** run |

`--docker` builds each image, requires a non-root `Config.User`, and lists `/home/ctf` with `ls` (not the challenge) to prove the flag is not in the image. **NOT RUN.**
Exploit scripts are never executed by these scripts. A shellcheck pass also removed a `printf | grep -q` under `pipefail` that could have missed a flag in the image.
