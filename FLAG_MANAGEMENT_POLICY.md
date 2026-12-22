# Flag Management Policy

Phase 0 audit, 2026-12-21. Defines how official flags are generated, stored,
injected, and kept out of both Git and participant packages.

## What was wrong

The v1.1 Dockerfile did `COPY --chown=1001:1001 flag.txt ./flag.txt` in the
runtime stage — baking the flag into an image layer at **build time**. Two
problems with that, not one:

1. **Git risk:** `flag.txt` has to exist as a literal file in the build
   context to be `COPY`'d. That's one accidental `git add .`, one missing
   `.gitignore` entry, or one `git add -f` away from landing in the
   repository history — and history is forever; a later `.gitignore` entry
   doesn't remove it from past commits.
2. **Image risk, independent of Git:** even if the repo stays clean, the
   flag is baked into a built image *layer*. Anyone who obtains the image
   itself (a leaked registry push, a shared build cache, a misconfigured
   public registry) can extract the flag directly from the image's
   filesystem layers — without ever attacking the running service. Baking a
   secret into an image conflates "build artifact" with "deployment
   secret," and the image is not something that needs the same
   confidentiality as the running container's live memory.

## The fix: runtime injection via Compose secrets

The flag is never part of the image. It is supplied at container *start*:

```yaml
services:
  <challenge-slug>:
    # ...
    secrets:
      - source: flag
        target: /home/ctf/flag.txt
        mode: 0400
secrets:
  flag:
    file: ./secrets/flag.txt
```

The challenge binary just opens `/home/ctf/flag.txt` as it always would —
whether that file arrived via `COPY` or a runtime mount is invisible to the
binary's own code, so this requires no change to how Account 02 designs the
challenge's flag-reading logic.

## File layout and Git hygiene

- `challenges/0N-*/challenge/secrets/flag.txt` — the **real** flag for that
  challenge. Never committed. Excluded via `.gitignore`
  (`**/secrets/flag.txt`).
- `challenges/0N-*/challenge/secrets/flag.txt.example` — a clearly fake
  placeholder (e.g. `XPLOITX{this_is_a_fake_local_test_flag_replace_me}`,
  see `infrastructure/docker/secrets/flag.txt.example`), committed, used for
  local development so `docker compose up` works out of the box without the
  real secret ever touching a developer's working tree.
- Local setup: `cp secrets/flag.txt.example secrets/flag.txt` before running
  Compose locally. That copy is gitignored.
- Real deployment: the real flag is written to `secrets/flag.txt` only on
  the actual deployment host (or injected by whatever CI/CD or secret store
  does the deploy), immediately before `docker compose up`, and is never
  itself committed anywhere.

## Keeping real flags out of participant packages

Whatever script or process builds the participant-facing download (the
binary + libc + loader + hints + README, no `solution/`, per `SECURITY.md`
and `.gitignore`) must explicitly exclude the entire `secrets/` directory
from that package — the same way `solution/` is already excluded. This is a
packaging-process requirement, not just a `.gitignore` one: `.gitignore`
only protects `git add`; a packaging script that does its own `cp -r` or
`tar` of a challenge directory must independently skip `secrets/`.

## Flag format

Unchanged: `XPLOITX{<challenge-slug>_<8-hex-random>}`. Generate the random
suffix with a CSPRNG (e.g. `openssl rand -hex 4`), not anything predictable.
