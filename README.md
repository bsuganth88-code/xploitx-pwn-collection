# XploitX — PWN & Binary Exploitation Lab

Five original, advanced-level PWN CTF challenges covering stack exploitation,
ROP, format string bugs, heap exploitation, and advanced ELF/reverse
engineering — for authorized CTF competitions and isolated educational labs.

**Status: Phase 0 — architecture approved, no challenge implementation has
started.** See `/DEVELOPMENT_ROADMAP.md` for the gated build sequence.

## Start here

| Document | Covers |
|---|---|
| `FINAL_ARCHITECTURE.md` | Platform, OS/glibc pin, flag format, design philosophy |
| `CHALLENGE_SPECIFICATIONS.md` | All five challenges: vuln class, mitigations, learning objectives |
| `TEAM_RESPONSIBILITY_MATRIX.md` | Five-account roles and per-challenge ownership |
| `DEVELOPMENT_ROADMAP.md` | Phase 0–6 sequence and approval gates |
| `GITHUB_SETUP_GUIDE.md` | How to stand this scaffold up as a real GitHub repo |
| `PHASE_0_APPROVAL_REPORT.md` | Honest status of every Phase 0 verification criterion |
| `XPLoitX_MASTER_PLAN_v1.1.md` | Everything above, consolidated into one reference |

## Repository layout

```
challenges/0N-*/     One folder per challenge (challenge/, exploit/, hints/, solution/)
docs/                 Long-form docs, filled in as each topic stabilizes
infrastructure/docker/ Shared Dockerfile/Compose/Makefile templates
scripts/              build-all.sh / validate-all.sh
reports/validation/   QA reports, one per challenge, before it ships
```

Official flags and `solution/` writeups are internal-only and excluded from
participant-facing distributions — see `.gitignore` and `SECURITY.md`.
