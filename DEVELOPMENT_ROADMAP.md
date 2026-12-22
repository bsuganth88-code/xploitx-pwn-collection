# Development Roadmap

| Phase | Scope | Gate |
|---|---|---|
| 0 | Architecture + specs + corrections + repo scaffolding (this round) | Explicit approval before Phase 1 — **pending** |
| 1 | CASCADE: design → implement → self-test → review → QA | Approval before Phase 2 |
| 2 | GADGETSMITH (includes the `ret2csu` verification step, `CHALLENGE_SPECIFICATIONS.md` §2) | Approval before Phase 3 + **workload/pace checkpoint** (`TEAM_RESPONSIBILITY_MATRIX.md`) |
| 3 | ECHO CHAMBER | Approval before Phase 4 |
| 4 | PHANTOM ALLOCATOR (corrected design, §4) | Approval before Phase 5 |
| 5 | GHOST LINKER | Approval before Phase 6 |
| 6 | Full-collection integration (`scripts/build-all.sh` / `scripts/validate-all.sh`), docs pass, release tag | Final release approval |

One challenge in flight at a time — no batch generation of all five, per
project rules.

## What this Phase 0 round included

- Repository scaffolding: folders, root governance files, `.github`
  templates, `docs/` stubs, generic `infrastructure/docker/*.template`
  files — **done, zero challenge code**.
- Technical corrections to the Phase 0 proposal: Challenge 04 mitigation
  fix, Challenge 01 canary mechanism, Challenge 02 verification caveat,
  Docker/libc pipeline specification.
- Team and per-challenge ownership corrections.

## What Phase 0 explicitly excludes

No `challenge.c`, no compiled binaries, no `solve.py`, no flags, and no real
(non-template) Dockerfiles for any challenge. That starts at Phase 1, after
explicit approval to proceed.
