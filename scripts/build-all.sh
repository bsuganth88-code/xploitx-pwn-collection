#!/usr/bin/env bash
# Builds every implemented challenge via its Makefile (`make release`) and
# fails if any build fails or does not leave the expected artifacts.
#
# Exit codes: 0 all built (or empty set with XPLOITX_ALLOW_EMPTY=1)
#             1 at least one challenge failed to build
#             2 a required tool is missing
#             3 no implemented challenges and XPLOITX_ALLOW_EMPTY not set
set -Eeuo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/lib/challenges.sh
. scripts/lib/challenges.sh

xp_need make gcc patchelf readelf || exit 2

built=0
failed=0
skipped=0
while IFS= read -r ch; do
  if ! xp_is_implemented "$ch"; then
    echo "== skipping $ch (not implemented yet)"
    skipped=$((skipped + 1))
    continue
  fi
  dir="$ch/challenge"
  echo "== building $ch =="
  if [ ! -f "$dir/Makefile" ]; then
    echo "FAIL: $dir has content but no Makefile" >&2
    failed=$((failed + 1))
    continue
  fi
  if ! make -C "$dir" release; then
    echo "FAIL: make release failed in $dir" >&2
    failed=$((failed + 1))
    continue
  fi
  bin="$(xp_binary_name "$dir" || true)"
  if [ -z "$bin" ] || [ "$bin" = "<binary>" ]; then
    echo "FAIL: $dir/Makefile does not define a real BIN (got '${bin}')" >&2
    failed=$((failed + 1))
    continue
  fi
  missing=""
  for f in "$bin" ld.so.2 libc.so.6; do
    [ -s "$dir/$f" ] || missing="$missing $f"
  done
  if [ -n "$missing" ]; then
    echo "FAIL: $dir is missing build outputs:$missing" >&2
    failed=$((failed + 1))
    continue
  fi
  built=$((built + 1))
done < <(xp_challenge_roots)

echo "-- build summary: built=$built failed=$failed skipped(not implemented)=$skipped"
if [ "$failed" -gt 0 ]; then
  exit 1
fi
if [ "$built" -eq 0 ]; then
  xp_handle_empty "built" || exit $?
fi
