# Docker Remediation

What this branch changes in `infrastructure/docker/` and `scripts/`, why, and how it was checked. It builds on the v1.2 policy in
`DOCKER_REMEDIATION_NOTES.md`. Evidence labels (EXECUTED / STATIC / NOT RUN) are defined in [INFRASTRUCTURE_AUDIT.md](INFRASTRUCTURE_AUDIT.md).

## 1. Image pinning (INF-01): pinned, not yet pulled

Both stages of the Dockerfile template use:

```
ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09
```

This is the multi-arch OCI **index** digest (build `noble-20261214`, includes `linux/amd64`, whose own manifest is `sha256:2cdbdced2e493da98397988c0b9d4da21e8d4e4294a9bda51ee17d2df95e246a`).

**How it was verified:** read over git from Docker's official [`docker-library/repo-info`](https://github.com/docker-library/repo-info/blob/master/repos/ubuntu/remote/24.04.md)
(commit `5709905`) and matched against the [Docker Hub layer page](https://hub.docker.com/layers/library/ubuntu/24.04/) for the tag.
**What that does not prove:** nobody on this branch has pulled or built it, because the registry was unreachable. The first `docker build` is the registry-side confirmation. A digest pull is content-addressed, so it either yields exactly this image or fails.

- `infrastructure/docker/image-digests.lock` is the single source of truth and records this provenance.
- `scripts/check-pins.sh` (EXECUTED) fails when a `FROM` has no digest, a placeholder or a malformed one, differs from the lockfile,
  references an unlisted image, or a `# syntax=` frontend is not digest-pinned. `FROM <earlier stage>` is handled. `--require-resolved` passes on this branch.
- `scripts/pin-images.sh` is for deliberate re-pins: it resolves the index digest, re-resolves it by digest, requires a `linux/amd64` manifest, writes the
  lockfile and rewrites every `FROM`. **Its registry step is NOT RUN**; its rewrite function is tested, and was used to apply the value above.
- The `# syntax=docker/dockerfile:1` line was removed: it pulls a floating frontend image. BuildKit's built-in frontend supports `RUN --mount=type=cache`.

A pinned base still gets security fixes only when someone re-pins. Do that before each event, then rebuild and re-verify every exploit.

## 2. ELF loader path (INF-02): EXECUTED natively

- Original v1.1 wiring (`PT_INTERP=./ld.so.2`): runs only from the bundle directory; elsewhere **exit 127 "required file not found"**.
- v1.2 made the interpreter absolute (`/home/ctf/ld.so.2`, RUNPATH `/home/ctf`). Kept. The Makefile names it `RUNTIME_DIR`, which must equal the Dockerfile `WORKDIR`.
- `release` reads the loader name from the binary's own `PT_INTERP`, copies it and the matching libc with `cp -L` (no `ldd`, so nothing executes the binary), patches, then runs `make check-loader`.
- `check-loader` fails unless `PT_INTERP` is `$(RUNTIME_DIR)/ld.so.2`, RUNPATH/RPATH is `$(RUNTIME_DIR)`, `ld.so.2` is executable, and
  `./ld.so.2 --library-path . --list ./<bin>` resolves (`--list` does not run the program). Negative cases fail in the tests.
- Tested as root with the fixture staged at `/home/ctf`: direct execution works from `/` and `/var`, and through `socat ... chdir=`. This is **not** a container run.
- Outside the container `./<bin>` exits 127 by design. Use `make run-local` or `./ld.so.2 --library-path . ./<bin>`, and say so in each challenge README.

## 3. Build flags (INF-05, INF-06): EXECUTED

| Wanted | Flags on Ubuntu 24.04 (checksec 2.6.0) |
|---|---|
| Full RELRO | `-Wl,-z,relro,-z,now` |
| Partial RELRO | `-Wl,-z,relro,-z,lazy` (`-Wl,-z,relro` alone gives **Full** with PIE) |
| No RELRO | `-Wl,-z,norelro` |

Checked with the toolchain on Ubuntu 24.04.5 (gcc 13.3), not inside the pinned image. `validate-all.sh` re-checks every built binary.
`infrastructure/validation/mitigation-profiles.tsv` encodes the matrix in `CHALLENGE_SPECIFICATIONS.md`. Rows 04 and 05 use `symbols = any` because the matrix says "Partial" and "Yes (core logic)", which checksec cannot express: tighten them once the binaries exist.

## 4. Dockerfile template

| Change | Reason |
|---|---|
| Flag not `COPY`'d (v1.2) | Image layers are cached, pushed and shared (INF-03) |
| `USER 1001:1001` numeric | Lets tooling prove non-root without resolving names |
| `chmod 500` binary, `555` loader, `444` libc | Minimal modes |
| `find / -xdev -perm /6000 -type f -exec chmod a-s {} +` | Remove setuid/setgid bits (NOT RUN) |
| `libc6-dev binutils` explicit in build stage | The Makefile needs `readelf` and libc headers |
| socat `-T 60`, `max-children=16`, `chdir=` | Idle and session limits; no inherited-cwd dependency for relative paths such as `flag.txt` |

## 5. Compose template review

Rendered with placeholders filled and checked with `docker compose config` (schema only, EXECUTED). Everything about enforcement is NOT RUN.

| Area | Setting | Notes |
|---|---|---|
| Privileges | `user: "1001:1001"`, `cap_drop: [ALL]`, `no-new-privileges`, no `privileged`, no Docker socket, no host mounts except the single flag file | socat on a port above 1024 needs no capability. Default seccomp/AppArmor profiles stay on (never set `unconfined`). |
| Filesystem | `read_only: true`, `/tmp` tmpfs `noexec,nosuid,nodev,size=8m`, flag mounted as a secret | A challenge that must write elsewhere should add a specific tmpfs, not drop `read_only`. |
| Resources | `pids_limit: 128`, `mem_limit` = `memswap_limit` = 256m, `cpus: 0.5`, `ulimits` `nofile` 256 and `core: 0` | `core: 0` matters in a pwn lab: core pipes are handled by the **host** `core_pattern`. `nproc` is deliberately unset (it counts per uid across the host). Load-test these values. |
| Network | dedicated bridge, `enable_icc: "false"`, bind `127.0.0.1` unless `BIND_ADDR` says otherwise | Ports follow the plan: 13371 to 13375. |
| Operations | `init: true`, healthcheck (TCP connect, 30 s), `json-file` log rotation 10 MB × 3, `restart: unless-stopped` | The healthcheck spawns one short session per probe. |
| Flag | `secrets:` file → `/home/ctf/flag.txt`, no `mode:` | Docker's [Compose reference](https://docs.docker.com/reference/compose-file/container-spec.md): `uid`, `gid`, `mode` are ignored for `file:` sources (bind mount). See FLAG_MANAGEMENT.md. |

### Network: restricting outbound traffic

Do not set `internal: true` on the network: to my knowledge Docker does not publish ports from internal networks, so the challenge would be unreachable
(not confirmed by the docs I checked, and not tested). Restrict outbound traffic on the **host** instead. Sketch, **untested**; adapt the names:

```bash
BR="br-$(docker network inspect -f '{{printf "%.12s" .Id}}' xploitx-<slug>_ctf)"
sudo iptables -I DOCKER-USER -i "$BR" ! -o "$BR" -m conntrack --ctstate NEW -j DROP
```

It drops new connections *initiated by* the container to anything outside its bridge and leaves replies to clients alone. It does not cover traffic to the host itself (that goes through `INPUT`), and IPv6 needs its own rule if enabled.
Until a filter is in place, treat a compromised challenge container as able to make outbound connections.

## 6. `validate-all.sh` and `build-all.sh` (INF-04, INF-12): EXECUTED

| Situation | v1.1 | v1.2 | This branch |
|---|---|---|---|
| Challenge dir has no binary | exit 0 (reproduced) | fails | fails |
| checksec or docker missing | skipped | fails up front | exit 2 up front |
| checksec exits non-zero | ignored | fails | fails |
| checksec prints nothing or non-JSON | passed | passed | fails |
| Mitigations differ from the matrix | not compared | not compared | fails |
| Binary selection | glob of every file | first executable found (`ld.so.2` also qualifies) | `make print-bin` |
| Wrong loader wiring | not checked | not checked | fails |
| `COPY` of a flag, `.dockerignore` gaps, tracked flag path | not checked | not checked | fails |
| Half-filled challenge directory | skipped | skipped unless it has a Dockerfile | fails |
| Nothing to validate | exit 0 | exit 0 | exit 3 unless `XPLOITX_ALLOW_EMPTY=1` |

The v1.2 column is from reading the script, except the first and binary-selection rows, which were also run against a fixture.
A `--static` or `--docker` run states in its summary which stage was **not** run. `--docker` builds each image, requires a non-root `Config.User`, and lists `/home/ctf` with `ls` (not the challenge) to prove the flag is not in the image. **NOT RUN.**
Exploit scripts are never executed by these scripts; `QA_REQUIREMENTS.md` keeps that a human step.
