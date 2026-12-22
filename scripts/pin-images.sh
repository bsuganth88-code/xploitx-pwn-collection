#!/usr/bin/env bash
# Resolves each image in infrastructure/docker/image-digests.lock to its
# current immutable digest from the registry, writes the lockfile, and rewrites
# every FROM line in challenge Dockerfiles and the Dockerfile template.
#
#   scripts/pin-images.sh              resolve, verify and write
#   scripts/pin-images.sh --dry-run    resolve and verify, change nothing
#
# Needs network access to the registry and `docker buildx`. It pins the
# multi-arch index digest, so every platform pulls the exact same content.
#
# STATUS: NOT EXECUTED against a real registry in the session that wrote it
# (registry access was blocked). The resolve step is therefore unverified; the
# rewrite step (apply_pin) is covered by tests/infra/run-tests.sh using a
# synthetic digest. Review the diff before committing the result.
set -Eeuo pipefail

LOCK=infrastructure/docker/image-digests.lock
TARGETS_GLOB=(challenges/*/challenge/Dockerfile infrastructure/docker/Dockerfile.template)

# Rewrites `FROM <image>[@sha256:...]` to `FROM <image>@sha256:<hex>` in $3.
apply_pin() {
  local image="$1" digest="$2" file="$3" esc
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "refusing malformed digest '$digest'" >&2; return 1; }
  esc="${image//./\\.}"
  sed -E -i "s#^(FROM[[:space:]]+(--platform=[^[:space:]]+[[:space:]]+)?)${esc}(@sha256:[A-Za-z0-9_]+)?([[:space:]]|\$)#\\1${image}@${digest}\\4#" "$file"
}

resolve_digest() {
  local image="$1" json digest
  json="$(docker buildx imagetools inspect "$image" --format '{{json .Manifest}}')"
  digest="$(printf '%s' "$json" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["digest"])')"
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "bad digest from registry for $image: '$digest'" >&2; return 1; }
  # Verify: the digest must resolve again by digest and offer linux/amd64.
  json="$(docker buildx imagetools inspect "${image%%:*}@${digest}" --format '{{json .Manifest}}')"
  printf '%s' "$json" | python3 -I -c '
import json, sys
m = json.load(sys.stdin)
plats = {(p["platform"]["os"], p["platform"]["architecture"]) for p in m.get("manifests", []) if "platform" in p}
sys.exit(0 if ("linux", "amd64") in plats else 1)
' || { echo "digest $digest for $image has no linux/amd64 manifest" >&2; return 1; }
  printf '%s\n' "$digest"
}

main() {
  cd "$(dirname "$0")/.."
  local dry=0
  [ "${1:-}" = "--dry-run" ] && dry=1
  command -v docker >/dev/null || { echo "FATAL: docker not found" >&2; exit 2; }
  command -v python3 >/dev/null || { echo "FATAL: python3 not found" >&2; exit 2; }

  local tmp line image digest f
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  while IFS= read -r line; do
    case "$line" in ''|'#'*) printf '%s\n' "$line" >> "$tmp"; continue ;; esac
    read -r image _ <<< "$line"
    digest="$(resolve_digest "$image")"
    echo "resolved $image -> $digest"
    printf '%s %s\n' "$image" "$digest" >> "$tmp"
    if [ "$dry" -eq 0 ]; then
      for f in "${TARGETS_GLOB[@]}"; do
        [ -f "$f" ] && apply_pin "$image" "$digest" "$f"
      done
    fi
  done < "$LOCK"
  if [ "$dry" -eq 1 ]; then
    echo "dry run: nothing written"
    return 0
  fi
  cp "$tmp" "$LOCK"
  echo "Wrote $LOCK. Now run scripts/check-pins.sh --require-resolved, then compare the digest"
  echo "with a second source (Canonical's published image / registry UI) before committing."
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
