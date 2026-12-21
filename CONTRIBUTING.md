# Contributing

This is a five-account coordinated build (see `TEAM_RESPONSIBILITY_MATRIX.md`).
GitHub is the shared source of truth — separate Claude sessions do not share
context with each other, so decisions and state must live here, not in chat.

## Workflow

1. One GitHub Issue per challenge, using `.github/ISSUE_TEMPLATE/challenge-epic.md`.
2. Branch per challenge/stage: `feature/0N-<challenge-slug>`.
3. One Pull Request per stage, using `.github/PULL_REQUEST_TEMPLATE.md` —
   must include `checksec` output and an exploit transcript, or an explicit
   `STATUS: NOT TESTED`.
4. No challenge is merged to `main` without: a QA report in
   `reports/validation/`, independent review sign-off, and the Definition of
   Done checklist in the issue fully checked.
5. Never fabricate test results, terminal output, or exploit success. Mark
   anything unverified as `STATUS: NOT TESTED` rather than omitting it.

## Handoff block

When work moves between accounts, paste this into the relevant Issue/PR:

```
## Handoff — Challenge 0X: <name>
From: Account 0Y (<role>)   →   To: Account 0Z (<role>)
State: design | implementation | testing | review
Decisions locked: ...
Open questions: ...
Files touched: ...
Next action: ...
```
