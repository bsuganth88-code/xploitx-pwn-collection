#!/usr/bin/env bash
# Repository secret scan with no external dependencies (git + grep -P).
# Catches: real-looking XploitX flags, private-key blocks, common token shapes,
# and tracked files whose names say "secret" (flag.txt, *.pem, *.key, .env ...).
# Tracked *.example placeholders (e.g. secrets/flag.txt.example) are allowed.
# It prints file:line and the rule name only, never the matched text.
#
#   scripts/scan-secrets.sh             scan tracked files in the working tree
#   scripts/scan-secrets.sh --history   also scan every commit on every ref
#
# This is a floor, not a replacement for gitleaks in CI (CI_CD_PLAN.md).
# Exit codes: 0 clean | 1 findings | 2 tool error
set -Eeuo pipefail
cd "$(dirname "$0")/.."

history=0
[ "${1:-}" = "--history" ] && history=1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "FATAL: not a git repository" >&2; exit 2; }
grep -qP 'test' <<< 'test' 2>/dev/null || { echo "FATAL: grep -P (PCRE) is required" >&2; exit 2; }

# Documentation/test flag values that are explicitly not secrets.
ALLOWED='00000000|deadbeef|f7a9c2b1'
declare -A RULES=(
  [xploitx-flag]="XPLOITX\\{[a-z0-9-]+_(?!(${ALLOWED})\\})[0-9a-f]{8}\\}"
  [private-key-block]='-----BEGIN ([A-Z0-9]+ )?PRIVATE KEY-----'
  [github-token]='gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}'
  [aws-access-key-id]='AKIA[0-9A-Z]{16}'
  [slack-token]='xox[baprs]-[A-Za-z0-9-]{10,}'
)
NAME_RE='(^|/)(flag\.txt|\.env(\..*)?|id_(rsa|ed25519)[^/]*|[^/]*\.(pem|key|priv|p12|pfx))$|(^|/)secrets/'
SELF=scripts/scan-secrets.sh

findings=0
report() { echo "FINDING [$1] $2" >&2; findings=$((findings + 1)); }

scan_tree() { # $1 = revision or "" for the working tree
  local rev="$1" rule out
  for rule in "${!RULES[@]}"; do
    if [ -z "$rev" ]; then
      out="$(git grep -n -I -o -P -e "${RULES[$rule]}" -- . ":(exclude)$SELF" 2>/dev/null || true)"
    else
      out="$(git grep -n -I -o -P -e "${RULES[$rule]}" "$rev" -- . ":(exclude)$SELF" 2>/dev/null || true)"
    fi
    [ -z "$out" ] && continue
    # keep "[rev:]path:line" and drop the matched text
    while IFS= read -r l; do report "$rule" "$(printf '%s' "$l" | awk -F: -v r="$rev" '{ if (r != "") print $1":"$2":"$3; else print $1":"$2 }')"; done <<< "$out"
  done
  if [ -z "$rev" ]; then
    out="$(git ls-files | grep -E "$NAME_RE" | grep -Ev '\.example$' || true)"
  else
    out="$(git ls-tree -r --name-only "$rev" | grep -E "$NAME_RE" | grep -Ev '\.example$' || true)"
  fi
  while IFS= read -r l; do
    if [ -n "$l" ]; then report "secret-like-filename" "${rev:+${rev:0:12}:}$l"; fi
  done <<< "$out"
  return 0
}

scan_tree ""
if [ "$history" -eq 1 ]; then
  while IFS= read -r c; do scan_tree "$c"; done < <(git rev-list --all)
fi

echo "-- scan-secrets: findings=$findings (history scanned: $([ "$history" -eq 1 ] && echo yes || echo no))"
[ "$findings" -eq 0 ]
