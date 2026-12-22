# Flag Management

Rule: **a production flag exists only in the deployed host's `secrets/` file.** It is never committed, never copied into an image,
never passed as a command-line argument, never printed by tooling, and never written into a writeup or PR transcript.
Evidence labels are defined in [INFRASTRUCTURE_AUDIT.md](INFRASTRUCTURE_AUDIT.md).

## Format

`XPLOITX{<slug>_<8 lowercase hex>}` (from `FINAL_ARCHITECTURE.md`). Checked by `^XPLOITX\{[a-z0-9-]+_[0-9a-f]{8}\}$`.
The random part is 32 bits. That is fine for a rate-limited CTF flag but it is not a cryptographic secret, so protect the file rather than rely on guessing cost.

## Two kinds of flag

| Kind | Where it may appear | Values |
|---|---|---|
| **Reserved (development/documentation)** | Source, docs, writeups, PR transcripts, tests | `<slug>_00000000`, `<slug>_deadbeef`, `<slug>_f7a9c2b1` |
| **Production** | Only `challenges/<NN-name>/challenge/secrets/flag.txt` on the deployment host | Randomly generated, never reserved |

`XPLOITX{c4sc4d3_f7a9c2b1}` in `FINAL_ARCHITECTURE.md` has the production format, so it is **burned**: it is reserved, allowed in docs, and refused by the deploy tool.
Use reserved values when an exploit transcript is needed in a PR or writeup, with a dev flag deployed via `--dev`.

## Lifecycle

```bash
# 1. on the deployment host: create the flag (random, mode 444 in a 700 directory)
scripts/deploy-flag.sh 01-stack

# 2. verify before starting: format, not reserved, untracked, gitignored, modes
scripts/deploy-flag.sh 01-stack --check

# 3. start (the compose file mounts the file read-only at /home/ctf/flag.txt)
cd challenges/01-stack/challenge && docker compose up -d --build

# rotate (new random flag; restart afterwards)
scripts/deploy-flag.sh 01-stack --rotate

# use a flag supplied by the organisers (read from stdin, never argv)
printf '%s\n' "$FLAG_FROM_VAULT" | scripts/deploy-flag.sh 01-stack --rotate --from-stdin

# local development with a reserved value
printf '%s\n' 'XPLOITX{stack_00000000}' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin --dev
```

`deploy-flag.sh` refuses to overwrite without `--rotate`, refuses symlinks, validates the format, refuses reserved values without `--dev`, writes atomically,
and prints the path but never the value. Exit codes: 64 usage · 65 invalid flag · 66 `--check` failed · 73 exists.

## Why a file, and why these modes

- **File, not environment variable.** Environment variables appear in `docker inspect`, `/proc/<pid>/environ` and crash logs, and children inherit them.
- **Not in the image.** The Dockerfile has no `COPY flag.txt`, `.dockerignore` excludes `flag.txt` and `secrets/`, and `validate-all.sh --docker` lists
  `/home/ctf` in the built image to prove it (NOT RUN).
- **Mode 444 inside a 700 directory.** Other host users cannot traverse the directory. The container user (uid 1001) reads the bind-mounted inode, whose
  mode is 444. This relies on how bind mounts resolve the path at start-up as root. **NOT RUN in a container**: confirm with
  `docker compose exec <svc> cat /home/ctf/flag.txt` once on the real host. Rootless Docker or user-namespace remapping changes ownership rules: re-check there.
- **Mounted read-only** over a read-only root filesystem.

## What is checked automatically

| Check | Where | Status |
|---|---|---|
| Flag-shaped strings, private-key blocks, common tokens, secret-like filenames (`flag.txt`, `*.pem`, `*.key`, `.env`, `secrets/`) in tracked files and **all history** | `scripts/scan-secrets.sh [--history]` | EXECUTED in tests; 0 findings on this repo's two commits |
| Same, with gitleaks and a custom `xploitx-flag` rule | `infrastructure/ci/gitleaks.toml` (proposed) | NOT RUN |
| `.gitignore` covers `flag.txt`, `**/secrets/`, keys, `.env*` | `.gitignore` | STATIC; `deploy-flag.sh --check` verifies `check-ignore` (EXECUTED) |
| Dockerfile does not COPY a flag; `.dockerignore` excludes it; no tracked flag path | `validate-all.sh --static` | EXECUTED in tests |
| Flag not in the built image | `validate-all.sh --docker` | NOT RUN |

`scan-secrets.sh` prints `file:line` and a rule name, never the matched text (tested).

## Writeups, hints and participant bundles

- Writeups and exploit transcripts use reserved flag values only.
- The participant bundle is binary + `libc.so.6` + `ld.so.2` (+ source if the challenge allows). It must be assembled from `challenge/` outputs, never from a
  directory that contains `secrets/`. A `make dist` target that enforces this is recommended but **not implemented**.
- The project instructions show `flag.txt` at each challenge's root. Update that layout: the deploy-time file lives in `challenge/secrets/`, and nothing named `flag.txt` should be tracked.

## If a production flag leaks

1. Rotate: `scripts/deploy-flag.sh <NN-name> --rotate`, restart the container.
2. Remove it from wherever it appeared. If it reached git history, rewrite history and force-push only with the team's agreement, and treat the old value as public regardless
   (forks and clones keep it). Rotation is the real fix.
3. Re-run `scripts/scan-secrets.sh --history`.
4. Tell the organisers if any solves happened under the old flag.

## Limits

- Anyone who gets code execution in the container can read the flag. That is the intended win condition, not a flaw.
- One flag per challenge. Per-team or per-instance flags need a platform (CTFd dynamic flags or similar) and are out of scope.
- The flag file is visible to host administrators and anyone with Docker access on the host.
- Backups of the deployment host contain the flag.
