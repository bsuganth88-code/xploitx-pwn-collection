#!/usr/bin/env bash
# Runs checksec + docker build for every challenge that has a Dockerfile.
# Does NOT run exploits — that stays a per-challenge, human-reviewed step
# (see CONTRIBUTING.md and the PR template's evidence requirement).
set -euo pipefail
cd "$(dirname "$0")/.."

found_any=0
for dir in challenges/*/challenge; do
  if [ -f "$dir/Dockerfile" ]; then
    found_any=1
    name=$(basename "$(dirname "$dir")")
    echo "== validating $name =="
    if [ -f "$dir"/*[!.]* ] 2>/dev/null && command -v checksec >/dev/null 2>&1; then
      checksec --file="$dir"/* || true
    fi
    (cd "$dir" && docker build -t "xploitx-$name:validate" .)
  fi
done

if [ "$found_any" -eq 0 ]; then
  echo "No challenges implemented yet. See DEVELOPMENT_ROADMAP.md."
fi
