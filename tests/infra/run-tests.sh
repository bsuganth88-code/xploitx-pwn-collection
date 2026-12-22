#!/usr/bin/env bash
# Regression tests for the infrastructure scripts. Everything runs in throwaway
# temp repositories against a BENIGN fixture program (prints a line, echoes one
# line of input). No challenge code, exploit or real flag is involved: digests
# and flags below are synthetic and exist only inside the temp directories.
#
#   tests/infra/run-tests.sh
#
# Needs: bash, git, gcc, make, patchelf, readelf, checksec, python3, grep -P.
# Optional (reported as SKIPPED, never as passed): docker (compose config), socat.
# NOT covered: docker build/run, registry access (scripts/pin-images.sh resolve step).
set -u
SRC_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAKE_DIGEST="sha256:$(printf 'a%.0s' $(seq 64))"
OTHER_DIGEST="sha256:$(printf 'b%.0s' $(seq 64))"

pass=0; fail=0; skip=0
ok()   { pass=$((pass + 1)); echo "ok      - $1"; }
nok()  { fail=$((fail + 1)); echo "NOT OK  - $1" >&2; }
skp()  { skip=$((skip + 1)); echo "SKIPPED - $1"; }
# expect_rc <expected> <description> <command...>
expect_rc() {
  local want="$1" desc="$2" got; shift 2
  "$@" >"$WORK/last.out" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else nok "$desc (exit $got, wanted $want)"; sed 's/^/        | /' "$WORK/last.out" | tail -8 >&2; fi
}
need() { command -v "$1" >/dev/null 2>&1 || { echo "FATAL: test needs $1" >&2; exit 2; }; }
for t in git gcc make patchelf readelf checksec python3; do need "$t"; done

new_repo() { # $1 = name; prints path
  local r="$WORK/$1" d
  mkdir -p "$r"
  cp -R "$SRC_ROOT/scripts" "$SRC_ROOT/infrastructure" "$r/"
  cp "$SRC_ROOT/.gitignore" "$r/"
  for d in 01-stack 02-rop 03-format-string 04-heap 05-advanced-elf; do
    mkdir -p "$r/challenges/$d/challenge"; : > "$r/challenges/$d/challenge/.gitkeep"
  done
  printf 'ubuntu:24.04 %s\n' "$FAKE_DIGEST" > "$r/infrastructure/docker/image-digests.lock"
  ( cd "$r" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm init )
  printf '%s' "$r"
}

# make_fixture <repo> <pie: -no-pie -fno-PIE | -pie -fPIE> <relro: lazy|now>
make_fixture() {
  local r="$1" pie="$2" relro="$3" d="$1/challenges/01-stack/challenge" t="$1/infrastructure/docker"
  rm -f "$d/.gitkeep"
  cat > "$d/challenge.c" <<'EOF'
#include <stdio.h>
int main(void){ char b[64]; setvbuf(stdout,NULL,_IONBF,0); puts("fixture ready"); if(fgets(b,sizeof b,stdin)) printf("echo: %s",b); return 0; }
EOF
  sed "s/<binary>/fixbin/g; s/^PIE      := .*/PIE      := $pie/; s/^RELRO    := .*/RELRO    := -Wl,-z,relro,-z,$relro/" "$t/Makefile.template" > "$d/Makefile"
  sed "s/sha256:[0-9a-f]\\{64\\}/$FAKE_DIGEST/g; s/<binary>/fixbin/g; s/<port>/13371/g; s/<org>/example/; s/<name>/fixture/" "$t/Dockerfile.template" > "$d/Dockerfile"
  sed "s/<challenge-slug>/fixture/g; s/<port>/13371/g" "$t/docker-compose.template.yml" > "$d/docker-compose.yml"
  cp "$t/dockerignore.template" "$d/.dockerignore"
  ( cd "$r" && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm fixture )
}
build_fixture() { make -C "$1/challenges/01-stack/challenge" release >"$WORK/build.log" 2>&1; }
validate() { ( cd "$1" && shift && scripts/validate-all.sh "$@" ); }

echo "### validate-all.sh / build-all.sh"
R="$(new_repo empty)"
expect_rc 3 "empty repo fails closed (exit 3) by default"              validate "$R" --static
expect_rc 0 "empty repo passes only with XPLOITX_ALLOW_EMPTY=1"        env XPLOITX_ALLOW_EMPTY=1 bash -c "cd '$R' && scripts/validate-all.sh --static"
expect_rc 3 "build-all fails closed on an empty repo"                  bash -c "cd '$R' && scripts/build-all.sh"
expect_rc 0 "build-all with XPLOITX_ALLOW_EMPTY=1 is a visible no-op"  env XPLOITX_ALLOW_EMPTY=1 bash -c "cd '$R' && scripts/build-all.sh"

R="$(new_repo good)"; make_fixture "$R" "-no-pie -fno-PIE" lazy
expect_rc 1 "implemented challenge with NO built binary fails"          validate "$R" --static
if build_fixture "$R"; then ok "fixture builds with the template Makefile (incl. check-loader)"; else nok "fixture build"; tail -5 "$WORK/build.log" >&2; fi
expect_rc 0 "good fixture passes the static stage"                      validate "$R" --static
expect_rc 1 "XPLOITX_REQUIRE_ALL fails while other challenges are unimplemented" env XPLOITX_REQUIRE_ALL=1 bash -c "cd '$R' && scripts/validate-all.sh --static"
grep -q 'stages NOT run: docker' "$WORK/last.out" && ok "single-stage run states which stage was NOT run" || nok "summary does not state skipped stage"
expect_rc 0 "build-all builds the fixture and verifies outputs"         bash -c "cd '$R' && scripts/build-all.sh"

D="$R/challenges/01-stack/challenge"
mv "$D/fixbin" "$D/fixbin.hold";            expect_rc 1 "missing binary fails"               validate "$R" --static; mv "$D/fixbin.hold" "$D/fixbin"
mv "$D/ld.so.2" "$D/ld.so.2.hold";          expect_rc 1 "missing ld.so.2 fails"              validate "$R" --static; mv "$D/ld.so.2.hold" "$D/ld.so.2"
cp "$D/fixbin" "$D/fixbin.hold"; patchelf --set-rpath . "$D/fixbin"
expect_rc 1 "wrong RUNPATH (not \$ORIGIN) fails the loader check"       validate "$R" --static; mv "$D/fixbin.hold" "$D/fixbin"
cp "$D/fixbin" "$D/fixbin.hold"; patchelf --set-interpreter /lib64/ld-linux-x86-64.so.2 "$D/fixbin"
expect_rc 1 "wrong PT_INTERP fails the loader check"                    validate "$R" --static; mv "$D/fixbin.hold" "$D/fixbin"
expect_rc 0 "restored fixture passes again"                             validate "$R" --static
mkdir -p "$D/secrets"; echo 'XPLOITX{this_is_a_fake_local_test_flag_replace_me}' > "$D/secrets/flag.txt.example"; ( cd "$R" && git add challenges/01-stack/challenge/secrets/flag.txt.example )
expect_rc 0 "a tracked secrets/flag.txt.example placeholder is allowed"  validate "$R" --static
( cd "$R" && git rm -q -f --cached challenges/01-stack/challenge/secrets/flag.txt.example ); rm -f "$D/secrets/flag.txt.example"; rmdir "$D/secrets"

# checksec failure modes via shims placed first on PATH
SH="$WORK/shim"; mkdir -p "$SH"
printf '#!/bin/sh\nexit 1\n'                         > "$SH/checksec"; chmod +x "$SH/checksec"
expect_rc 1 "checksec exiting non-zero fails (no '|| true')"            env PATH="$SH:$PATH" bash -c "cd '$R' && scripts/validate-all.sh --static"
printf '#!/bin/sh\nexit 0\n'                         > "$SH/checksec"
expect_rc 1 "checksec printing nothing fails"                           env PATH="$SH:$PATH" bash -c "cd '$R' && scripts/validate-all.sh --static"
printf '#!/bin/sh\necho not-json\nexit 0\n'          > "$SH/checksec"
expect_rc 1 "checksec printing garbage fails"                           env PATH="$SH:$PATH" bash -c "cd '$R' && scripts/validate-all.sh --static"
expect_rc 1 "xp_need reports a missing tool"                            bash -c ". '$R/scripts/lib/challenges.sh'; PATH=/nonexistent xp_need checksec"

R2="$(new_repo pie)"; make_fixture "$R2" "-pie -fPIE" lazy; build_fixture "$R2"
expect_rc 1 "PIE binary vs 'no PIE' profile is a mismatch"              validate "$R2" --static
R3="$(new_repo relro)"; make_fixture "$R3" "-no-pie -fno-PIE" now; build_fixture "$R3"
expect_rc 1 "Full RELRO vs 'partial' profile is a mismatch"             validate "$R3" --static

R4="$(new_repo copyflag)"; make_fixture "$R4" "-no-pie -fno-PIE" lazy; build_fixture "$R4"
sed -i 's#^USER 1001:1001#COPY flag.txt ./flag.txt\nUSER 1001:1001#' "$R4/challenges/01-stack/challenge/Dockerfile"
expect_rc 1 "Dockerfile that COPYs flag.txt fails"                      validate "$R4" --static
R5="$(new_repo half)"; : > "$R5/challenges/02-rop/challenge/stray.txt"
expect_rc 1 "half-implemented challenge (stray file only) fails"        validate "$R5" --static

echo "### check-pins.sh"
P="$(new_repo pins)"; T="$P/infrastructure/docker/Dockerfile.template"
sed 's/sha256:[0-9a-f]\{64\}/sha256:<RESOLVE_AND_PIN_AT_BUILD_TIME>/' "$T" > "$P/ph.Dockerfile"
expect_rc 0 "placeholder form passes only in --template mode"           bash -c "cd '$P' && scripts/check-pins.sh --file ph.Dockerfile --template"
expect_rc 1 "placeholder form fails in strict mode"                     bash -c "cd '$P' && scripts/check-pins.sh --file ph.Dockerfile"
expect_rc 0 "the real template matches the real lockfile, fully resolved" bash -c "cd '$SRC_ROOT' && scripts/check-pins.sh --require-resolved --file infrastructure/docker/Dockerfile.template"
sed "s/sha256:[0-9a-f]\\{64\\}/$FAKE_DIGEST/g" "$T" > "$P/ok.Dockerfile"
expect_rc 0 "Dockerfile with lockfile digest passes (build+runtime FROM)" bash -c "cd '$P' && scripts/check-pins.sh --file ok.Dockerfile"
sed "s/sha256:[0-9a-f]\\{64\\}/$OTHER_DIGEST/g" "$T" > "$P/diff.Dockerfile"
expect_rc 1 "digest different from lockfile fails"                      bash -c "cd '$P' && scripts/check-pins.sh --file diff.Dockerfile"
printf 'FROM ubuntu:24.04\n' > "$P/tag.Dockerfile"
expect_rc 1 "tag-only FROM fails"                                       bash -c "cd '$P' && scripts/check-pins.sh --file tag.Dockerfile"
printf '# syntax=docker/dockerfile:1\nFROM ubuntu:24.04@%s\n' "$FAKE_DIGEST" > "$P/syn.Dockerfile"
expect_rc 1 "unpinned '# syntax=' frontend fails"                       bash -c "cd '$P' && scripts/check-pins.sh --file syn.Dockerfile"
printf 'FROM ubuntu:24.04@%s AS build\nFROM build AS x\n' "$FAKE_DIGEST" > "$P/stage.Dockerfile"
expect_rc 0 "FROM <earlier stage> is not treated as an unpinned image"  bash -c "cd '$P' && scripts/check-pins.sh --file stage.Dockerfile"
printf 'ubuntu:24.04 UNRESOLVED\n' > "$P/infrastructure/docker/image-digests.lock"
expect_rc 1 "--require-resolved fails on an UNRESOLVED lockfile"        bash -c "cd '$P' && scripts/check-pins.sh --require-resolved"
expect_rc 1 "UNRESOLVED lockfile makes a pinned Dockerfile fail"        bash -c "cd '$P' && scripts/check-pins.sh --file ok.Dockerfile"

echo "### pin-images.sh (rewrite step only, synthetic digest)"
cp "$T" "$P/rw.Dockerfile"
if ( cd "$P" && . scripts/pin-images.sh && apply_pin ubuntu:24.04 "$FAKE_DIGEST" rw.Dockerfile ) \
   && [ "$(grep -c "^FROM ubuntu:24.04@$FAKE_DIGEST" "$P/rw.Dockerfile")" = 2 ] \
   && grep -q " AS build$" "$P/rw.Dockerfile" && grep -q " AS runtime$" "$P/rw.Dockerfile"; then ok "apply_pin rewrites both FROM lines and keeps AS names"; else nok "apply_pin rewrite"; fi
if ( cd "$P" && . scripts/pin-images.sh && apply_pin ubuntu:24.04 "$OTHER_DIGEST" rw.Dockerfile ) && [ "$(grep -c "@$OTHER_DIGEST" "$P/rw.Dockerfile")" = 2 ]; then ok "apply_pin replaces an existing digest (re-pin)"; else nok "apply_pin re-pin"; fi
expect_rc 1 "apply_pin refuses a malformed digest"                      bash -c "cd '$P' && . scripts/pin-images.sh && apply_pin ubuntu:24.04 sha256:nothex rw.Dockerfile"

echo "### deploy-flag.sh"
F="$(new_repo flag)"; FS="$F/challenges/01-stack/challenge/secrets/flag.txt"
expect_rc 0 "generates a flag"                                          bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack"
[ "$(stat -c %a "$FS")" = 444 ] && [ "$(stat -c %a "$(dirname "$FS")")" = 700 ] && ok "file mode 444, directory mode 700" || nok "modes"
grep -Eq '^XPLOITX\{stack_[0-9a-f]{8}\}$' "$FS" && ok "generated flag matches XPLOITX{<slug>_<8hex>}" || nok "flag format"
VAL="$(head -n1 "$FS")"; grep -qF "$VAL" "$WORK/last.out" && nok "flag value leaked to stdout" || ok "flag value not printed"
expect_rc 0 "--check passes (valid, untracked, ignored)"                bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack --check"
expect_rc 73 "refuses to overwrite without --rotate"                    bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack"
cp "$FS" "$WORK/old.flag"; expect_rc 0 "--rotate replaces"             bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack --rotate"
cmp -s "$FS" "$WORK/old.flag" && nok "rotate produced the same flag" || ok "rotate produced a new flag"
expect_rc 65 "reserved value (stdin) refused"                           bash -c "cd '$F' && echo 'XPLOITX{stack_deadbeef}' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin"
expect_rc 0  "reserved value allowed with --dev"                        bash -c "cd '$F' && echo 'XPLOITX{stack_deadbeef}' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin --dev"
expect_rc 65 "malformed flag refused"                                   bash -c "cd '$F' && echo 'FLAG{nope}' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin"
expect_rc 64 "path traversal in challenge name refused"                 bash -c "cd '$F' && scripts/deploy-flag.sh ../../etc"
expect_rc 65 "--check rejects a reserved value in a deployed file"      bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack --check"
PH='XPLOITX{this_is_a_fake_local_test_flag_replace_me}'
expect_rc 65 "committed dev placeholder refused without --dev"          bash -c "cd '$F' && echo '$PH' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin"
expect_rc 0  "committed dev placeholder accepted with --dev"            bash -c "cd '$F' && echo '$PH' | scripts/deploy-flag.sh 01-stack --rotate --from-stdin --dev"
expect_rc 0  "--check --dev accepts the deployed dev placeholder"       bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack --check --dev"
( cd "$F" && scripts/deploy-flag.sh 01-stack --rotate >/dev/null && git add -f challenges/01-stack/challenge/secrets/flag.txt )
expect_rc 66 "--check fails when the flag file is tracked by git"       bash -c "cd '$F' && scripts/deploy-flag.sh 01-stack --check"

echo "### scan-secrets.sh"
S="$(new_repo scan)"
expect_rc 0 "clean repository passes"                                   bash -c "cd '$S' && scripts/scan-secrets.sh"
mkdir -p "$S/x/secrets"; echo 'XPLOITX{this_is_a_fake_local_test_flag_replace_me}' > "$S/x/secrets/flag.txt.example"; ( cd "$S" && git add x/secrets/flag.txt.example )
expect_rc 0 "a tracked secrets/flag.txt.example placeholder is not a finding" bash -c "cd '$S' && scripts/scan-secrets.sh"
printf 'see XPLOITX{stack_00000000} and XPLOITX{stack_deadbeef}\n' > "$S/docs.md"; ( cd "$S" && git add docs.md )
expect_rc 0 "reserved documentation flags are allowed"                  bash -c "cd '$S' && scripts/scan-secrets.sh"
# Synthetic secrets are assembled at runtime so no literal secret-shaped text is committed.
printf 'real XPLOITX{stack_%s}\n' 1a2b3c4d > "$S/leak.md"; ( cd "$S" && git add leak.md )
expect_rc 1 "real-looking flag is a finding"                            bash -c "cd '$S' && scripts/scan-secrets.sh"
grep -q '1a2b3c4d' "$WORK/last.out" && nok "scanner printed the secret" || ok "scanner output does not contain the matched secret"
( cd "$S" && git rm -qf --cached leak.md && git -c user.name=t -c user.email=t@example.invalid commit -qam "drop" 2>/dev/null; git add leak.md; git -c user.name=t -c user.email=t@example.invalid commit -qm "add leak"; git rm -qf leak.md; git -c user.name=t -c user.email=t@example.invalid commit -qm "remove leak" )
expect_rc 0 "after removal the working tree is clean"                   bash -c "cd '$S' && scripts/scan-secrets.sh"
expect_rc 1 "--history still finds the removed flag"                    bash -c "cd '$S' && scripts/scan-secrets.sh --history"
S2="$(new_repo scan2)"; printf -- '-----BEGIN %s PRIVATE KEY-----\nx\n' OPENSSH > "$S2/k.txt"; : > "$S2/flag.txt"; ( cd "$S2" && git add -f k.txt flag.txt )
expect_rc 1 "private-key block and tracked flag.txt are findings"       bash -c "cd '$S2' && scripts/scan-secrets.sh"
git -C "$SRC_ROOT" ls-files >/dev/null 2>&1 && expect_rc 0 "the real repository (tracked files) is clean" bash -c "cd '$SRC_ROOT' && scripts/scan-secrets.sh"

echo "### compose template and native loader smoke"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  C="$WORK/compose"; mkdir -p "$C/secrets"; echo 'XPLOITX{example_00000000}' > "$C/secrets/flag.txt"
  sed 's/<challenge-slug>/example/g; s/<port>/13371/g; s/<binary>/fixbin/g' "$SRC_ROOT/infrastructure/docker/docker-compose.template.yml" > "$C/docker-compose.yml"
  expect_rc 0 "docker compose config accepts the rendered template (schema only)" bash -c "cd '$C' && docker compose config -q"
else skp "docker compose config (docker/compose plugin not available)"; fi
D="$R/challenges/01-stack/challenge"
echo "### local run through the loader, and direct execution at the runtime path"
expect_rc 0   "run-local style invocation (loader + --library-path .) works outside the container" bash -c "cd '$D' && echo hi | ./ld.so.2 --library-path . ./fixbin | grep -q 'echo: hi'"
expect_rc 127 "direct ./bin outside the container fails (interpreter /home/ctf/ld.so.2 absent): documented, expected" bash -c "[ ! -e /home/ctf/ld.so.2 ] && cd '$D' && echo hi | ./fixbin"
if [ "$(id -u)" = 0 ] && [ ! -e /home/ctf ]; then
  mkdir -p /home/ctf && cp "$D/fixbin" "$D/ld.so.2" "$D/libc.so.6" /home/ctf/
  expect_rc 0 "direct exec at /home/ctf works from cwd=/"           bash -c "cd / && echo hi | /home/ctf/fixbin | grep -q 'echo: hi'"
  expect_rc 0 "direct exec at /home/ctf works from another cwd"      bash -c "cd /var && echo hi | /home/ctf/fixbin | grep -q 'echo: hi'"
  if command -v socat >/dev/null 2>&1; then
    PORT=$((40000 + RANDOM % 20000))
    socat -T 5 "TCP-LISTEN:$PORT,bind=127.0.0.1,reuseaddr,fork,max-children=4" "EXEC:/home/ctf/fixbin,chdir=/home/ctf" & SP=$!
    sleep 0.5
    got="$( ( exec 3<>/dev/tcp/127.0.0.1/$PORT; echo hi >&3; timeout 3 cat <&3 ) 2>/dev/null )"
    kill "$SP" 2>/dev/null; wait "$SP" 2>/dev/null
    case "$got" in *"echo: hi"*) ok "socat EXEC (T/max-children/chdir options) serves the fixture natively (not a container)" ;; *) nok "socat smoke (got '$got')" ;; esac
  else skp "socat smoke test (socat not installed)"; fi
  rm -f /home/ctf/fixbin /home/ctf/ld.so.2 /home/ctf/libc.so.6; rmdir /home/ctf
else skp "direct exec at /home/ctf and socat smoke (needs root and no existing /home/ctf)"; fi

echo
echo "tests: passed=$pass failed=$fail skipped=$skip"
[ "$fail" -eq 0 ]
