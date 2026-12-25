#!/usr/bin/env bash
# Test for mac/remote-access-check.sh, run by the bash macOS ships. sudo and every inspected tool are stubs first on PATH
# that print a marker and record the call: the log holds all 12 sections with their markers and ends DONE; without
# sudo (the password refused) the sudo parts say so and the rest still runs; no tool is called with a changing verb.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap '[ -n "${KEEPTMP:-}" ] || rm -rf -- "$tmp"' EXIT
fails=0; ok() { echo "ok   $*"; }; bad() { echo "FAIL $*"; fails=$((fails + 1)); }
mkdir -p "$tmp/bin"
calls="$tmp/calls"
stub() { printf '#!/bin/bash\necho "%s $*" >> "%s"\n%s\n' "$1" "$calls" "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub sudo 'if [ "$1" = -v ]; then [ -z "${FAKE_NOSUDO:-}" ]; exit; fi; [ "$1" = -n ] && shift; [ -n "${FAKE_NOSUDO:-}" ] && exit 1; exec "$@"'
for t in sw_vers who systemsetup launchctl defaults lsof sfltool sqlite3 profiles systemextensionsctl kmutil scutil security; do
  stub "$t" "echo \"MARK-$t\""
done
stub ps 'echo "  PID USER COMM"; echo "  777 user /Applications/Some.app/Contents/MacOS/Some"'
stub sfltool 'echo "   Name: MARK-sfltool"'   # the script keeps only Name/Type/... lines
stub security 'echo "    \"labl\"<blob>=\"MARK-security\""'   # and only "labl" lines

run() { local name="$1"; shift; mkdir -p "$tmp/$name"
  env PATH="$tmp/bin:$PATH" "$@" bash "$root/mac/remote-access-check.sh" --log-dir "$tmp/$name" > "$tmp/$name/out" 2>&1 < /dev/null || echo "rc=$?" >> "$tmp/$name/out"
  log=$(ls "$tmp/$name"/EVIDENCE-remote-access-check-*.txt 2>/dev/null | head -n 1); }

run full X=1
[ -n "$log" ] && grep -q '^Status:     DONE' "$log" && ok "full: log written, DONE" || bad "full: $(tail -n 3 "$tmp/full/out")"
n=$(grep -c '^==== [0-9]*\. ' "$log" || true); [ "$n" = 12 ] && ok "full: 12 sections" || bad "full: $n sections"
miss=""; for m in systemsetup lsof sfltool sqlite3 profiles systemextensionsctl kmutil scutil security; do grep -q "MARK-$m" "$log" || miss="$miss $m"; done
[ -z "$miss" ] && ok "full: every inspected tool's output in the log" || bad "full: no output from:$miss"
grep -q "/Applications/Some.app" "$log" && ok "full: a non-system program listed" || bad "full: ps"
grep -q '^Script:     mac/remote-access-check.sh v1.1' "$log" && ok "full: evidence header" || bad "full: header"

: > "$calls"; run nosudo FAKE_NOSUDO=1
grep -q '^Status:     DONE' "$log" && grep -q "no sudo: the parts that need it are skipped" "$log" && grep -q "(skipped: needs sudo)" "$log" && ok "no sudo: skipped parts named, DONE" || bad "nosudo: $(tail -n 3 "$tmp/nosudo/out")"
! grep -q -E '^ +none( loaded| \(or needs sudo\))?$' <(sed -n '/^==== 2\./,/^==== 3\./p; /^==== 4\./,/^==== 5\./p; /^==== 7\./,/^==== 8\./p' "$log") \
  && [ "$(grep -c '(skipped: needs sudo)' "$log")" -ge 7 ] && ok "no sudo: nothing it could not check reads as none" || bad "nosudo: an unchecked part reads as none ($(grep -c '(skipped: needs sudo)' "$log") skipped lines): $(grep -E '^ +none' "$log" | tr '\n' '|')"
grep -q "MARK-scutil" "$log" && ok "no sudo: the rest still runs" || bad "nosudo: rest missing"

grep -E -i ' (-set|setremote|enable|disable|delete|remove|load |unload|bootout|kill|-install)' "$calls" && bad "a changing command was called" || ok "read-only: no changing command called"
echo; [ "$fails" -eq 0 ] && echo "ALL PASS" || { echo "$fails FAILED"; exit 1; }
