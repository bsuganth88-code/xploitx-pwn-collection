# GitHub Setup Guide

How to turn this downloaded scaffold into a real `xploitx-pwn-collection`
GitHub repository. This session has no connected GitHub integration, so
these are steps for you (or Account 03, per `TEAM_RESPONSIBILITY_MATRIX.md`)
to run.

## 1. Initialize and push

```bash
unzip xploitx-pwn-collection.zip
cd xploitx-pwn-collection
git init
git add .
git commit -m "Phase 0: architecture, specs, and repository scaffolding"
git branch -M main
git remote add origin git@github.com:<your-org-or-user>/xploitx-pwn-collection.git
git push -u origin main
```

## 2. Branch protection (recommended)

On `main`: require at least one PR review before merge, require status
checks once CI exists, disallow force-push. This operationalizes "no account
overwrites another's work without review" from the collaboration rules.

## 3. Open the Phase 1 issue

Use `.github/ISSUE_TEMPLATE/challenge-epic.md` to open
"[Challenge 01] CASCADE — epic", assign Account 02 (per
`TEAM_RESPONSIBILITY_MATRIX.md`), and paste the first handoff block once
Account 01 approves the Phase 1 start.

## 4. Branch naming

`feature/01-stack`, `feature/02-rop`, `feature/03-format-string`,
`feature/04-heap`, `feature/05-advanced-elf` — matching the `challenges/0N-*`
folder names.

## 5. Connecting Claude to GitHub (optional)

If you'd rather have a Claude session read/write the repo directly instead
of moving files between sessions by hand, check claude.ai's connector
directory for a GitHub connector and connect it there. A quick check from
this session didn't surface one, so this step is on you rather than
something done here.

## 6. Where things live once implementation starts

- `challenges/0N-*/challenge/` — replace with real `Dockerfile`/
  `docker-compose.yml`/`Makefile`, copied from `infrastructure/docker/
  *.template` with placeholders filled in.
- `reports/validation/` — one QA report per challenge before it's marked
  ready (format in `PHASE_0_APPROVAL_REPORT.md`).
- `docs/*.md` — currently stubs pointing back to the Phase 0 deliverables;
  expand each once its topic has a real challenge's worth of experience
  behind it.
