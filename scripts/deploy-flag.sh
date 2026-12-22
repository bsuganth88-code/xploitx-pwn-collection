#!/usr/bin/env bash
# Creates, rotates or checks the deploy-time flag file for one challenge.
# The flag is written to challenges/<dir>/challenge/secrets/flag.txt, which is
# gitignored, excluded from the Docker build context, and bind-mounted
# read-only into the container by docker-compose (`secrets:`).
#
#   scripts/deploy-flag.sh <NN-name> [--slug SLUG]        generate a random flag
#   scripts/deploy-flag.sh <NN-name> --from-stdin         take the flag from stdin
#   scripts/deploy-flag.sh <NN-name> --rotate ...         replace an existing flag
#   scripts/deploy-flag.sh <NN-name> --check              verify, change nothing
#   add --dev to allow the reserved development values (never for production)
#
# The flag value is never printed and never accepted as a command-line argument
# (argv is visible to other users in `ps` and ends up in shell history).
# Format (FINAL_ARCHITECTURE.md): XPLOITX{<slug>_<8 lowercase hex>}
set -Eeuo pipefail
umask 077

FLAG_RE='^XPLOITX\{[a-z0-9-]+_[0-9a-f]{8}\}$'
# Values that appear in docs, tests or PR transcripts; never valid in production.
RESERVED_HEX="00000000 deadbeef f7a9c2b1"

usage() { sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
die() { echo "deploy-flag: $*" >&2; exit "${2:-1}"; }

[ $# -ge 1 ] || usage
name="$1"; shift
[[ "$name" =~ ^[0-9]{2}-[a-z0-9-]+$ ]] || die "challenge dir must look like 01-stack, got '$name'" 64

slug="${name#*-}"; rotate=0; from_stdin=0; check=0; dev=0
while [ $# -gt 0 ]; do
  case "$1" in
    --slug) shift; [ $# -gt 0 ] || usage; slug="$1" ;;
    --rotate) rotate=1 ;;
    --from-stdin) from_stdin=1 ;;
    --check) check=1 ;;
    --dev) dev=1 ;;
    *) usage ;;
  esac
  shift
done

root="$(cd "$(dirname "$0")/.." && pwd)"
cdir="$root/challenges/$name/challenge"
[ -d "$cdir" ] || die "no such challenge directory: challenges/$name/challenge" 64
sdir="$cdir/secrets"
file="$sdir/flag.txt"

is_reserved() {
  local hex="${1##*_}"; hex="${hex%\}}"
  local r
  for r in $RESERVED_HEX; do [ "$hex" = "$r" ] && return 0; done
  return 1
}

# Committed fake value from secrets/flag.txt.example (FLAG_MANAGEMENT_POLICY.md).
# Accepted only with --dev, so it can never be deployed as a production flag.
DEV_PLACEHOLDER='XPLOITX{this_is_a_fake_local_test_flag_replace_me}'

validate_flag() {
  if [ "$dev" -eq 1 ] && [ "$1" = "$DEV_PLACEHOLDER" ]; then return 0; fi
  [[ "$1" =~ $FLAG_RE ]] || die "flag does not match XPLOITX{<slug>_<8 hex>}" 65
  if [ "$dev" -eq 0 ] && is_reserved "$1"; then
    die "flag uses a reserved documentation/test value; generate a new one (or pass --dev for local testing)" 65
  fi
}

if [ "$check" -eq 1 ]; then
  [ -d "$sdir" ] && [ ! -L "$sdir" ] || die "missing secrets directory: $sdir" 66
  [ -f "$file" ] && [ ! -L "$file" ] || die "missing (or symlinked) flag file: $file" 66
  [ -s "$file" ] || die "flag file is empty" 66
  mode="$(stat -c '%a' "$file")"
  case "$mode" in 444) ;; *) die "unexpected mode $mode on $file (expected 444)" 66 ;; esac
  [ "$(stat -c '%a' "$sdir")" = "700" ] || die "secrets directory mode is not 700" 66
  value="$(head -n1 "$file")"
  validate_flag "$value"
  if git -C "$root" ls-files --error-unmatch -- "challenges/$name/challenge/secrets/flag.txt" >/dev/null 2>&1; then
    die "flag file is tracked by git" 66
  fi
  git -C "$root" check-ignore -q -- "challenges/$name/challenge/secrets/flag.txt" \
    || die "flag path is not gitignored" 66
  echo "deploy-flag: $file OK (format valid, not reserved, untracked, ignored, mode $mode)"
  exit 0
fi

if [ -e "$file" ] || [ -L "$file" ]; then
  [ "$rotate" -eq 1 ] || die "$file exists; pass --rotate to replace it" 73
fi

if [ "$from_stdin" -eq 1 ]; then
  [ ! -t 0 ] || die "--from-stdin needs piped input, not a terminal" 64
  IFS= read -r flag || true
  flag="${flag%$'\r'}"
else
  [[ "$slug" =~ ^[a-z0-9-]+$ ]] || die "slug must match [a-z0-9-]+" 64
  hex="$(head -c 4 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  flag="XPLOITX{${slug}_${hex}}"
fi
validate_flag "$flag"

mkdir -p "$sdir"
chmod 700 "$sdir"
[ ! -L "$sdir" ] || die "$sdir is a symlink" 73
tmp="$(mktemp "$sdir/.flag.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$flag" > "$tmp"
# 0444 on the FILE inside a 0700 DIRECTORY: other host users cannot traverse the
# directory, while the container user (uid 1001) can read the bind-mounted inode.
chmod 444 "$tmp"
mv -f "$tmp" "$file"
trap - EXIT
echo "deploy-flag: wrote $file (mode 444, directory mode 700). The flag value was not printed."
