# Team Responsibility Matrix

Status: corrected 2026-12-20 — fixes the Account 04/05 role mismatch from the
v1.0 proposal.

## Roles

| Account | Role | Owns | Does NOT do |
|---|---|---|---|
| 01 | Chief Architect and Integration | Specs, coordination, cross-challenge integration, final approval | Implementation |
| 02 | PWN Engineer | Stack, ROP, Format String, Heap implementation (all four technique challenges) | — |
| 03 | Infrastructure Engineer | Docker, CI/CD, repository structure, documentation, RE support | Exploit implementation |
| 04 | QA and Exploit Verification | Running/confirming exploits against actual builds, filing QA reports | Design sign-off |
| 05 | Independent Security Auditor | Independent review, final release sign-off | Implementation, QA execution |

## Per-challenge ownership

| # | Challenge | Coordinates | Implements | Independently reviewed by |
|---|---|---|---|---|
| 01 | CASCADE | — | Account 02 | Accounts 04, 05 |
| 02 | GADGETSMITH | — | Account 02 | Accounts 04, 05 |
| 03 | ECHO CHAMBER | Account 01 | Account 02 | Accounts 04, 05 |
| 04 | PHANTOM ALLOCATOR | Account 01 | Account 02 | Accounts 04, 05 |
| 05 | GHOST LINKER | Account 01 | Account 03 assists with RE | Accounts 04, 05 |

**Workload note:** Account 02 now owns implementation on all five challenges
(direct on 01–02, with Account 01 coordinating on 03–04). That's a real
concentration of work on one account/session — worth a second look before
Phase 1 starts. Flagging it; not objecting to the call.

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
