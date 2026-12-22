# CI/CD Plan

Status: **proposal.** The workflows live in `infrastructure/ci/proposed-workflows/` and are **not active**. I linted them with actionlint and yamllint
(EXECUTED, clean). They have never run on GitHub. Evidence labels are defined in [INFRASTRUCTURE_AUDIT.md](INFRASTRUCTURE_AUDIT.md).

Why not under `.github/workflows/` yet: until base-image digests are resolved, the `pins` job would be red by design, and I could not verify GitHub Action commit SHAs from this environment.

## Jobs

| Job | Runs | Catches | Locally verified? |
|---|---|---|---|
| `lint` | shellcheck, yamllint, render and `docker compose config -q` of the Compose template, hadolint on the rendered Dockerfile template | Script bugs (shellcheck caught a real fail-open `pipefail` bug here), schema errors | shellcheck, yamllint, compose schema: yes. **hadolint: no** |
| `infra-tests` | `tests/infra/run-tests.sh` | Regressions in validate/build/pin/flag/scan scripts | Yes: 59/59 |
| `pins` | `scripts/check-pins.sh` (strict), template in `--template` mode, `--require-resolved` on `main` and `release/*` | Unpinned or mismatched base images, floating `# syntax=` | Yes (tests) |
| `secrets` | `scripts/scan-secrets.sh --history` (`fetch-depth: 0`), then gitleaks with `infrastructure/ci/gitleaks.toml` | Flags, keys, tokens, secret-like files in any commit | Built-in scanner: yes. **gitleaks: no** |
| `build-and-validate` | `build-all.sh`, `validate-all.sh --static`, `validate-all.sh --docker` | Build failure, missing binary, mitigation drift from the matrix, loader wiring, flag in image, root image | Static stage: yes (fixture). **Docker stage: no** |
| `pin-digests` (manual) | `scripts/pin-images.sh`, then opens a PR | Resolves digests from a runner with registry access | **No** |

Cross-cutting: `permissions: contents: read` (only `pin-digests` gets write), `pull_request` trigger (never `pull_request_target`), concurrency cancel, no secrets used by any job.
Exploit scripts are not executed by CI (consistent with `CONTRIBUTING.md`). Exploit evidence stays a human-reviewed PR requirement.

## Adoption steps

1. Resolve digests (run the `pin-digests` workflow or `scripts/pin-images.sh` on a machine with registry access), review the PR, compare the digest with a second source.
2. Copy `infrastructure/ci/proposed-workflows/*.yml` to `.github/workflows/`.
3. Replace `@v4` tags with full commit SHAs (use Dependabot or `pinact`; I could not verify SHAs here). Check the gitleaks version and its release checksum, or switch to a vetted action.
4. Run once with `XPLOITX_ALLOW_EMPTY: "1"`. **Delete that variable when the first challenge lands**, so an empty or misconfigured tree can no longer pass.
5. Mark the jobs required in branch protection for `main` (as `GITHUB_SETUP_GUIDE.md` §2 intends) and disallow force-push.
6. Optional: enable GitHub secret scanning and push protection on the repository, in addition to the jobs above.

## Gaps and cautions

- The `build-and-validate` job rebuilds on `ubuntu-24.04` runners, not inside the pinned image. Exploit offsets depend on the **container's** libc. Build the binary inside the image
  (as the Dockerfile does) and treat the container-built `libc.so.6` and `ld.so.2` as authoritative. A job that extracts the three files from the built image and compares checksums with the participant bundle is a sensible next step (not written).
- `validate-all.sh --docker` proves "builds, non-root, no flag file in the image". It does not prove isolation or resource enforcement. That needs a start-up test on a real daemon
  (`docker compose up`, then `docker inspect` of limits, a connection test, a flag-read test). Not written.
- The proposed `pin-digests` job pushes a branch with `GITHUB_TOKEN`. Repository settings must allow Actions to create pull requests.
- Secret scanning cannot undo a leak. See FLAG_MANAGEMENT.md for rotation.
- Fork PRs get a read-only token. That is intended, since no job needs secrets.
