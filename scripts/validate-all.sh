#!/usr/bin/env bash
# Runs checksec + docker build for every challenge that has a Dockerfile.
# Does NOT run exploits — that stays a per-challenge, human-reviewed step
# (see CONTRIBUTING.md and the PR template's evidence requirement).
#
# Remediation (Phase 0 audit, 2026-12-21): fail-closed. Earlier version used
# `|| true` after checksec and silently skipped it if the tool wasn't
# installed — meaning a broken or missing validation step could report
# success. Every mandatory check below now either passes or stops the
# script; nothing is silently swallowed. See QA_REQUIREMENTS.md.
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in checksec docker; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "FAIL: required tool '$tool' not installed — cannot validate" >&2
    exit 1
  }
done

found_any=0
exit_code=0
for dir in challenges/*/challenge; do
  [ -f "$dir/Dockerfile" ] || continue
  found_any=1
  name=$(basename "$(dirname "$dir")")
  echo "== validating $name =="

  bin=$(find "$dir" -maxdepth 1 -type f -executable ! -name '*.sh' 2>/dev/null | head -n1)
  if [ -z "$bin" ]; then
    echo "FAIL: $name has a Dockerfile but no compiled binary to run checksec on" >&2
    exit_code=1
    continue
  fi

  # No `|| true` — a checksec failure now fails this script, not just this loop body.
  checksec --file="$bin"
  (cd "$dir" && docker build -t "xploitx-$name:validate" .)
done

if [ "$found_any" -eq 0 ]; then
  echo "No challenges implemented yet. See DEVELOPMENT_ROADMAP.md."
fi

exit "$exit_code"
