#!/usr/bin/env bash
# Verifies that Dockerfiles pin their base images by immutable digest and that
# the digests match infrastructure/docker/image-digests.lock.
#
#   scripts/check-pins.sh                    challenge Dockerfiles, strict
#   scripts/check-pins.sh --require-resolved also fail if the lockfile has UNRESOLVED entries
#   scripts/check-pins.sh --file <Dockerfile> [--template]
#                                            one file; --template also accepts the
#                                            <RESOLVE_AND_PIN_AT_BUILD_TIME> placeholder
#
# This script only reads files: it cannot tell whether a digest exists in a
# registry (scripts/pin-images.sh does that). It enforces that a real digest is
# present, well-formed, identical across stages, and equal to the lockfile.
# Exit codes: 0 ok, 1 violations, 2 usage/tool error.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

LOCK=infrastructure/docker/image-digests.lock
require_resolved=0
template=0
files=()
while [ $# -gt 0 ]; do
  case "$1" in
    --require-resolved) require_resolved=1 ;;
    --template) template=1 ;;
    --file) shift; [ $# -gt 0 ] || { echo "--file needs a path" >&2; exit 2; }; files+=("$1") ;;
    *) echo "usage: $0 [--require-resolved] [--file Dockerfile [--template]]" >&2; exit 2 ;;
  esac
  shift
done

[ -f "$LOCK" ] || { echo "FATAL: $LOCK not found" >&2; exit 2; }

declare -A lock=()
unresolved=0
while read -r image digest _; do
  case "$image" in ''|'#'*) continue ;; esac
  if [ -z "${digest:-}" ]; then
    echo "FAIL: malformed lockfile line for '$image'" >&2
    exit 1
  fi
  lock["$image"]="$digest"
  if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    unresolved=$((unresolved + 1))
  fi
done < "$LOCK"

violations=0
bad() { echo "FAIL: $*" >&2; violations=$((violations + 1)); }

if [ "$unresolved" -gt 0 ]; then
  if [ "$require_resolved" -eq 1 ]; then
    bad "$LOCK has $unresolved unresolved entr(y/ies); run scripts/pin-images.sh"
  else
    echo "NOTICE: $LOCK has $unresolved unresolved entr(y/ies); any Dockerfile that references them will fail below."
  fi
fi

if [ "${#files[@]}" -eq 0 ]; then
  while IFS= read -r f; do files+=("$f"); done < <(ls challenges/*/challenge/Dockerfile 2>/dev/null || true)
fi

check_file() {
  local file="$1" line image digest stage
  local -a stages=()
  local n=0
  if [ ! -f "$file" ]; then bad "$file: not found"; return; fi

  if grep -Eqi '^[[:space:]]*#[[:space:]]*syntax[[:space:]]*=' "$file"; then
    if ! grep -Eqi '^[[:space:]]*#[[:space:]]*syntax[[:space:]]*=.*@sha256:[0-9a-f]{64}' "$file"; then
      bad "$file: '# syntax=' frontend is not pinned by digest (floating Docker Hub image)"
    fi
  fi

  while IFS= read -r line; do
    n=$((n + 1))
    # FROM [--platform=x] image[@digest] [AS name]
    if [[ ! "$line" =~ ^FROM[[:space:]]+(--platform=[^[:space:]]+[[:space:]]+)?([^[:space:]@]+)(@(sha256:[^[:space:]]+))?([[:space:]]+[Aa][Ss][[:space:]]+([A-Za-z0-9_.-]+))?[[:space:]]*$ ]]; then
      bad "$file: unparseable FROM line: $line"
      continue
    fi
    image="${BASH_REMATCH[2]}"
    digest="${BASH_REMATCH[4]:-}"
    stage="${BASH_REMATCH[6]:-}"
    if [ "$image" = "scratch" ]; then
      [ -n "$stage" ] && stages+=("$stage")
      continue
    fi
    local is_stage=0 s
    for s in "${stages[@]:-}"; do [ "$s" = "$image" ] && is_stage=1; done
    if [ "$is_stage" -eq 1 ]; then
      [ -n "$stage" ] && stages+=("$stage")
      continue
    fi
    if [ -z "$digest" ]; then
      bad "$file: FROM $image has no @sha256 digest (tags are mutable)"
    elif [ "$digest" = "sha256:<RESOLVE_AND_PIN_AT_BUILD_TIME>" ]; then
      if [ "$template" -ne 1 ]; then bad "$file: FROM $image still has the <RESOLVE_AND_PIN_AT_BUILD_TIME> placeholder"; fi
    elif [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
      bad "$file: FROM $image has a malformed digest '$digest'"
    elif [ -z "${lock[$image]:-}" ]; then
      bad "$file: image '$image' is not listed in $LOCK"
    elif [ "${lock[$image]}" != "$digest" ]; then
      bad "$file: FROM $image digest differs from $LOCK"
    fi
    [ -n "$stage" ] && stages+=("$stage")
  done < <(grep -E '^FROM[[:space:]]' "$file" || true)
  if [ "$n" -eq 0 ]; then bad "$file: no FROM line found"; fi
}

for f in "${files[@]:-}"; do
  [ -n "$f" ] || continue
  check_file "$f"
done

echo "-- check-pins: files=${#files[@]} violations=$violations"
[ "$violations" -eq 0 ]
