# Team Responsibility Matrix

Status: v1.2 — corrected 2026-12-20 (Account 04/05 role mismatch) and
clarified 2026-12-21 (realistic workload plan, Phase 0 audit).

## Roles

| Account | Role | Owns | Does NOT do |
|---|---|---|---|
| 01 | Chief Architect and Integration | Specs, coordination, cross-challenge integration, final approval | Implementation |
| 02 | PWN Engineer | **Vulnerability design + `exploit/solve.py` only**, all five challenges | Dockerization, docs (see below) |
| 03 | Infrastructure Engineer | Docker, CI/CD, repository structure, documentation, RE support — **now including `Dockerfile`/`docker-compose.yml`/`Makefile` instantiation and README/hints formatting for every challenge, not just Challenge 05's RE assist** | Exploit implementation |
| 04 | QA and Exploit Verification | Running/confirming exploits against actual builds, filing QA reports | Design sign-off |
| 05 | Independent Security Auditor | Independent review, final release sign-off | Implementation, QA execution |

The split under Account 02/03 is new this round (see workload plan below):
Account 02's scope on each challenge is now `challenge.c` + `exploit/
solve.py` only; Account 03 takes the Docker/Compose/Makefile instantiation
(from the shared templates) and the challenge's docs on *every* challenge,
not only Challenge 05. This meaningfully narrows what Account 02 has to
deliver per challenge without touching the org chart you set.

## Per-challenge ownership

| # | Challenge | Coordinates | Vuln + exploit (02) | Docker/docs (03) | Independently reviewed by |
|---|---|---|---|---|---|
| 01 | CASCADE | — | Account 02 | Account 03 | Accounts 04, 05 |
| 02 | GADGETSMITH | — | Account 02 | Account 03 | Accounts 04, 05 |
| 03 | ECHO CHAMBER | Account 01 | Account 02 | Account 03 | Accounts 04, 05 |
| 04 | PHANTOM ALLOCATOR | Account 01 | Account 02 | Account 03 | Accounts 04, 05 |
| 05 | GHOST LINKER | Account 01 | Account 03 assists with RE | Account 03 | Accounts 04, 05 |

## Realistic workload plan (added per Phase 0 audit)

Account 02 still owns the exploit-dev work on all five challenges — that
wasn't changed, since it's your explicit call, not a design defect. What
this plan does is narrow *what "owns" means* per challenge (above) and give
a basis for sequencing and checking in on pace, rather than assuming a flat,
equal-effort schedule across five challenges:

| Challenge | Relative effort (CASCADE = 1x) | Why |
|---|---|---|
| CASCADE | 1x (baseline) | Establishes the reusable harness: pwntools scaffolding, local-run-vs-container parity, canary-leak-and-reuse pattern — reused by later challenges |
| GADGETSMITH | ~1.4x | Full mitigation stack + the `ret2csu` research/verification step |
| ECHO CHAMBER | ~1x | Comparable complexity to CASCADE, reuses the same harness |
| PHANTOM ALLOCATOR | ~1.8x | Heap bugs are typically the most debugging-intensive of the five; this is the challenge most likely to run long |
| GHOST LINKER | ~1.3x (Account 02's slice) | RE-heavy, but Account 03 absorbs part of the load here |

**Checkpoint:** re-assess pace and the org chart specifically after Phase 2
(GADGETSMITH) — not only at the final gate — since that's the point by
which roughly a third of the total estimated effort has passed and the
heaviest challenge (PHANTOM ALLOCATOR) is still ahead. This is advisory: it
doesn't change who's assigned anything, it just builds an explicit decision
point into the roadmap rather than discovering a problem only at Phase 6.

## Handoff protocol

Separate Claude sessions don't share context — every handoff goes through
GitHub (Issue/PR), never chat memory alone. Paste this into the relevant
Issue/PR whenever work moves between accounts:

```
## Handoff — Challenge 0X: <name>
From: Account 0Y (<role>)   →   To: Account 0Z (<role>)
State: design | implementation | testing | review
Decisions locked: ...
Open questions: ...
Files touched: ...
Next action: ...
```

Branches: `feature/0N-<challenge-slug>`. One PR per stage; merge requires the
PR template's checksec + exploit evidence, or an explicit `STATUS: NOT TESTED`.
