#!/usr/bin/env bash
# Shared helpers for scripts/*.sh. Source this file; do not execute it.
# Callers must already have done `cd` to the repository root.
# shellcheck shell=bash

# Prints challenge root directories (challenges/NN-name), one per line.
xp_challenge_roots() {
  local d
  for d in challenges/*/; do
    [ -d "$d" ] && printf '%s\n' "${d%/}"
  done
}

# A challenge counts as implemented as soon as its challenge/ directory holds
# anything other than .gitkeep. Once implemented, every required file must
# exist: a half-filled directory is an error, never a silent skip.
xp_is_implemented() {
  local c="$1/challenge" f
  [ -d "$c" ] || return 1
  for f in "$c"/* "$c"/.[!.]*; do
    [ -e "$f" ] || continue
    [ "$(basename "$f")" = ".gitkeep" ] && continue
    return 0
  done
  return 1
}

# Fails (return 1) and names the first missing tool.
xp_need() {
  local t
  for t in "$@"; do
    if ! command -v "$t" >/dev/null 2>&1; then
      echo "FATAL: required tool not found: $t" >&2
      return 1
    fi
  done
}

# Called when zero implemented challenges were found. $1 = past-tense verb.
# Fail closed unless the operator explicitly opted in for Phase 0.
xp_handle_empty() {
  if [ "${XPLOITX_ALLOW_EMPTY:-0}" = "1" ]; then
    echo "NOTICE: no implemented challenges found; NOTHING was $1 (XPLOITX_ALLOW_EMPTY=1)."
    return 0
  fi
  echo "ERROR: no implemented challenges found, so NOTHING was $1." >&2
  echo "       Set XPLOITX_ALLOW_EMPTY=1 only while no challenge exists yet (Phase 0)." >&2
  return 3
}

# Prints the binary name declared by the challenge Makefile (print-bin target).
xp_binary_name() {
  make -C "$1" --no-print-directory -s print-bin 2>/dev/null
}
