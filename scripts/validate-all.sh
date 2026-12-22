#!/usr/bin/env bash
# Validates every implemented challenge. Fail-closed: a missing file, missing
# binary, missing tool, unparseable checksec output or profile mismatch is a
# FAILURE, never a skip. Does NOT run exploits (that stays a per-challenge,
# human-reviewed step: see CONTRIBUTING.md and the PR template). Implements the
# fail-closed policy in QA_REQUIREMENTS.md.
#
#   scripts/validate-all.sh [--all|--static|--docker]
#
#   static : files present, pins, loader wiring, checksec vs profile, flag hygiene
#            (needs a built binary: run scripts/build-all.sh first)
#   docker : docker build, non-root image user, no flag inside the image
#   all    : both (default). A single-stage run says so in its summary.
#
# Environment:
#   XPLOITX_ALLOW_EMPTY=1  exit 0 when no challenge is implemented (Phase 0 only)
#   XPLOITX_REQUIRE_ALL=1  also fail if any challenge directory is unimplemented
#
# Exit codes: 0 all validated | 1 at least one failure | 2 missing tool/daemon
#             3 nothing to validate | 64 bad usage
set -Eeuo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/lib/challenges.sh
. scripts/lib/challenges.sh

PROFILES=infrastructure/validation/mitigation-profiles.tsv
run_static=1
run_docker=1
case "${1:---all}" in
  --all) ;;
  --static) run_docker=0 ;;
  --docker) run_static=0 ;;
  *) echo "usage: $0 [--all|--static|--docker]" >&2; exit 64 ;;
esac

if [ "$run_static" -eq 1 ]; then
  xp_need make readelf checksec python3 || exit 2
  [ -f "$PROFILES" ] || { echo "FATAL: $PROFILES not found" >&2; exit 2; }
fi
if [ "$run_docker" -eq 1 ]; then
  xp_need docker || exit 2
  if ! docker info >/dev/null 2>&1; then
    echo "FATAL: docker daemon is not reachable; the docker stage cannot run" >&2
    exit 2
  fi
fi

ch_failed=0
fail() { echo "  FAIL: $*" >&2; ch_failed=1; }

# Compares checksec's JSON for $1 (binary) with the profile row for $2.
check_profile() {
  local bin="$1" name="$2" out row
  if ! out="$(checksec --file="$bin" --output=json 2>&1)"; then
    fail "checksec exited non-zero: $out"; return
  fi
  if [ -z "$out" ]; then fail "checksec produced no output"; return; fi
  row="$(awk -F'\t' -v n="$name" '$1==n {print; exit}' "$PROFILES")"
  if [ -z "$row" ]; then fail "no row for '$name' in $PROFILES"; return; fi
  if ! printf '%s' "$out" | python3 -I -c '
import json, sys
row = sys.argv[1].split("\t")
want = dict(zip(("canary", "nx", "pie", "relro", "symbols"), row[1:6]))
try:
    data = json.load(sys.stdin)
    got = next(iter(data.values()))
except Exception as e:
    print("  unparseable checksec JSON: %s" % e, file=sys.stderr); sys.exit(1)
bad = []
for key, expected in want.items():
    actual = got.get(key)
    if actual is None:
        bad.append("%s: missing from checksec output" % key)
    elif expected != "any" and actual != expected:
        bad.append("%s: expected %s, checksec says %s" % (key, expected, actual))
for b in bad: print("  mitigation mismatch - " + b, file=sys.stderr)
sys.exit(1 if bad else 0)
' "$row"; then
    fail "checksec result does not match $PROFILES"
  fi
}

static_checks() {
  local ch="$1" dir="$1/challenge" name bin f
  name="$(basename "$ch")"
  for f in Makefile Dockerfile docker-compose.yml .dockerignore challenge.c; do
    [ -f "$dir/$f" ] || fail "required file missing: $dir/$f"
  done
  [ -f "$dir/Makefile" ] || return 0
  bin="$(xp_binary_name "$dir" || true)"
  if [ -z "$bin" ] || [ "$bin" = "<binary>" ]; then
    fail "Makefile does not define a real BIN (got '${bin}')"; return 0
  fi
  for f in "$bin" ld.so.2 libc.so.6; do
    [ -s "$dir/$f" ] || fail "build output missing or empty: $dir/$f (run scripts/build-all.sh)"
  done
  [ -s "$dir/$bin" ] || return 0

  make -C "$dir" --no-print-directory check-loader >/dev/null 2>&1 \
    || fail "loader wiring check failed (make -C $dir check-loader)"
  check_profile "$dir/$bin" "$name"

  # Flag hygiene: flags must never enter the image or the repository.
  [ ! -f "$dir/Dockerfile" ] || ! grep -Eiq '^[[:space:]]*(COPY|ADD)[^#]*flag' "$dir/Dockerfile" \
    || fail "Dockerfile COPY/ADDs a flag file; flags are injected at deploy time"
  if [ -f "$dir/.dockerignore" ]; then
    grep -Eq '^(\*\*/)?flag\.txt$' "$dir/.dockerignore" || fail ".dockerignore does not exclude flag.txt"
    grep -Eq '^secrets/?$' "$dir/.dockerignore" || fail ".dockerignore does not exclude secrets/"
  fi
  if [ -n "$(git ls-files -- "$dir/flag.txt" "$dir/secrets" 2>/dev/null | grep -Ev '\.example$' || true)" ]; then
    fail "a flag or secrets path (other than a *.example placeholder) is tracked by git under $dir"
  fi
  [ ! -f "$dir/Dockerfile" ] || scripts/check-pins.sh --file "$dir/Dockerfile" >/dev/null \
    || fail "Dockerfile base images are not pinned/consistent (run scripts/check-pins.sh --file $dir/Dockerfile)"
}

docker_checks() {
  local ch="$1" dir="$1/challenge" name img user listing
  name="$(basename "$ch")"
  img="xploitx-$name:validate"
  if ! docker build -t "$img" "$dir"; then fail "docker build failed"; return 0; fi
  user="$(docker image inspect --format '{{.Config.User}}' "$img" 2>/dev/null || true)"
  case "$user" in
    ''|0|0:*|root|root:*) fail "image runs as root (Config.User='${user}')" ;;
  esac
  if listing="$(docker run --rm --network none --entrypoint /bin/ls "$img" -1 /home/ctf 2>&1)"; then
    if grep -qx 'flag.txt' <<< "$listing"; then
      fail "flag.txt exists inside the image; flags must be injected at deploy time"
    fi
  else
    fail "could not list /home/ctf in the image: $listing"
  fi
}

passed=0; failed=0; skipped=0; implemented=0
declare -a report=()
while IFS= read -r ch; do
  if ! xp_is_implemented "$ch"; then
    skipped=$((skipped + 1)); report+=("SKIPPED  $ch (not implemented yet)"); continue
  fi
  implemented=$((implemented + 1))
  echo "== validating $ch =="
  ch_failed=0
  [ "$run_static" -eq 1 ] && static_checks "$ch"
  [ "$run_docker" -eq 1 ] && docker_checks "$ch"
  if [ "$ch_failed" -eq 0 ]; then
    passed=$((passed + 1)); report+=("PASSED   $ch")
  else
    failed=$((failed + 1)); report+=("FAILED   $ch")
  fi
done < <(xp_challenge_roots)

echo
echo "== summary =="
printf '%s\n' "${report[@]:-}"
stages=""
[ "$run_static" -eq 1 ] && stages="static"
[ "$run_docker" -eq 1 ] && stages="${stages:+$stages+}docker"
not_run=""
[ "$run_static" -eq 0 ] && not_run="static"
[ "$run_docker" -eq 0 ] && not_run="docker"
echo "stages run: $stages${not_run:+ | stages NOT run: $not_run}"
echo "passed=$passed failed=$failed skipped(not implemented)=$skipped"
echo "note: exploit scripts are never executed by this script."

if [ "$failed" -gt 0 ]; then exit 1; fi
if [ "$implemented" -eq 0 ]; then xp_handle_empty "validated" || exit $?; exit 0; fi
if [ "${XPLOITX_REQUIRE_ALL:-0}" = "1" ] && [ "$skipped" -gt 0 ]; then
  echo "ERROR: XPLOITX_REQUIRE_ALL=1 and $skipped challenge(s) are not implemented" >&2
  exit 1
fi
