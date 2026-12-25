#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015  # check expressions are evaluated later by check(); ok/bad never fail
# Test for mac/duality-validate.sh --transfer: limactl, docker, shasum, osascript, pbcopy and pbpaste are stubs, so no
# VM, container, clipboard or subscription is used. Cases: a passing link is on the clipboard while the dialog is open
# and gone afterwards; neither the link nor the exit address reaches the output or the log, and neither is on a command
# line; Cancel and Ctrl+C clear the clipboard; a clipboard the user has since changed is left alone; no passing link:
# no dialog; without --transfer nothing is copied; --transfer with a source that uses no subscription is refused.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
mkdir -p "$tmp/bin" "$tmp/kit"
printf 'KIT' > "$tmp/kit/podkop-engine_1.14.6-r30_openwrt_aarch64_cortex-a53.apk"
pw="pw$RANDOM$RANDOM"   # made at run time: nothing here looks like a secret
link="trojan://$pw@host.invalid:443?type=ws#x"
ip='198.51.100.77'
stub() { cat > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
stub shasum <<'S'
#!/bin/bash
in=$(cat)
[ "$in" = KIT ] && echo "$(sed -n 's/^expected=//p' "$STUB_ROOT/mac/duality-validate.sh")  -" || echo "0  -"
S
stub limactl <<S
#!/bin/bash
echo "limactl \$*" >> "$tmp/args"
case "\$*" in
  *mktemp*) echo /tmp/duality.ABCDEFGH ;;
  *"python3 -I -B"*)
    cat > /dev/null
    echo "profile=01 trojan transport=ws security=tls config=ok https204=ok exit_ipv4=changed"
    case "\$*" in *" transfer"*) ;; *) exit 0 ;; esac
    if [ "\${STUB_PASS:-1}" = 1 ]; then echo "selected=01"; printf 'PRIVATE-LINK=%s\nPRIVATE-EXIT=%s\n' '$link' '$ip' >&2
    else echo "selected=none"; exit 1; fi ;;
  *) cat > /dev/null 2>&1 || true ;;
esac
S
stub docker <<'S'
#!/bin/bash
case "$1" in run) echo cid123 ;; exec) echo bytes ;; esac
S
stub pbcopy <<S
#!/bin/bash
cat > "$tmp/clip"
S
stub pbpaste <<S
#!/bin/bash
cat "$tmp/clip" 2>/dev/null || true
S
stub osascript <<S
#!/bin/bash
echo "osascript \$*" >> "$tmp/args"
case "\$*" in *"Paste only"*) echo "https://sub.invalid/v1/sub/synthetic"; exit 0 ;; esac
cat > "$tmp/dialog"
cp "$tmp/clip" "$tmp/at-dialog" 2>/dev/null || true
case "\${STUB_DIALOG:-done}" in
  cancel) exit 1 ;;
  changed) printf 'something of the user' > "$tmp/clip" ;;
  int) kill -INT \$PPID; sleep 1 ;;
esac
echo "button returned:Done"
S
run() {   # EXPECTED-EXIT ENV... -- ARGS...
  local want="$1"; shift
  local envs=(); while [ "$1" != -- ]; do envs+=("$1"); shift; done; shift
  rm -rf "$tmp/log" "$tmp/clip" "$tmp/at-dialog" "$tmp/dialog"; : > "$tmp/args"; rc=0
  env PATH="$tmp/bin:$PATH" STUB_ROOT="$root" P_NONINTERACTIVE=1 DUALITY_OSASCRIPT="$tmp/bin/osascript" DUALITY_PBCOPY="$tmp/bin/pbcopy" DUALITY_PBPASTE="$tmp/bin/pbpaste" ${envs[@]+"${envs[@]}"} perl -e 'alarm 60; exec @ARGV' bash "$root/mac/duality-validate.sh" \
    --vm testvm --kit "$tmp/kit" --log-dir "$tmp/log" "$@" > "$tmp/out" 2>&1 < /dev/null || rc=$?
  sleep 1   # the log is written through tee, which ends after the script
  [ "$rc" -eq "$want" ] || echo "     (exit $rc, wanted $want: $(tail -n 4 "$tmp/out" | tr '\n' ' '))"
}
no_secret() { ! grep -r -q -F -e "$pw" -e "$ip" "$tmp/out" "$tmp/log" "$tmp/args"; }
cleared() { [ ! -s "$tmp/clip" ]; }

run 0 X=1 -- --source dialog --transfer
check "transfer: passes" '[ "$rc" = 0 ]'
check "transfer: the link was on the clipboard while the dialog was open" '[ "$(cat "$tmp/at-dialog")" = "$link" ]'
check "transfer: the dialog names the exit address to expect" 'grep -q "$ip" "$tmp/dialog"'
check "transfer: the clipboard is cleared afterwards" 'cleared'
check "transfer: no link or exit address in output, log or command lines" 'no_secret'
check "transfer: the log says what happened" 'grep -q "selected=01" "$tmp"/log/EVIDENCE-* && grep -q "clipboard=cleared" "$tmp"/log/EVIDENCE-*'
run 1 STUB_DIALOG=cancel -- --source dialog --transfer
check "cancel: clipboard cleared, FAILED" '[ "$rc" = 1 ] && cleared && no_secret'
run 130 STUB_DIALOG=int -- --source dialog --transfer
check "Ctrl+C during the dialog: clipboard cleared" 'cleared && no_secret'
run 0 STUB_DIALOG=changed -- --source dialog --transfer
check "a clipboard changed by the user meanwhile is left alone" '[ "$(cat "$tmp/clip")" = "something of the user" ]'
run 1 STUB_PASS=0 -- --source dialog --transfer
check "no passing link: no dialog, nothing copied" '[ "$rc" = 1 ] && [ ! -e "$tmp/dialog" ] && [ ! -e "$tmp/clip" ] && grep -q "selected=none" "$tmp/out"'
run 0 X=1 -- --source dialog
check "without --transfer nothing is copied" '[ "$rc" = 0 ] && [ ! -e "$tmp/clip" ] && [ ! -e "$tmp/dialog" ]'
check "the script reaches the system programs only through the replaceable names" '! grep -v "^[A-Z]*=\${DUALITY_\|^OSASCRIPT=\|^#" "$root/mac/duality-validate.sh" | grep -q -E "/usr/bin/(osascript|pbcopy|pbpaste)"'
run 2 X=1 -- --source control --transfer
check "--transfer needs a real source: exit 2" '[ "$rc" = 2 ]'

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
