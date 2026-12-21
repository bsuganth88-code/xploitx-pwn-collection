#!/usr/bin/env bash
# Builds every challenge that actually has a Makefile yet. Phase 0: this will
# currently build nothing, since no challenge has been implemented.
set -euo pipefail
cd "$(dirname "$0")/.."

found_any=0
for dir in challenges/*/challenge; do
  if [ -f "$dir/Makefile" ]; then
    found_any=1
    echo "== building $dir =="
    make -C "$dir" release
  else
    echo "== skipping $dir (no Makefile yet) =="
  fi
done

if [ "$found_any" -eq 0 ]; then
  echo "No challenges implemented yet. See DEVELOPMENT_ROADMAP.md."
fi
