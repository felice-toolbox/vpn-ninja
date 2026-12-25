#!/usr/bin/env bash
# shellcheck disable=SC2154  # set by lib/params.sh
# v1.1. Validate an authorized subscription in a dedicated, running arm64 Linux Lima VM.
# Example: bash mac/duality-validate.sh --vm vpn-ninja-duality --kit DIR --log-dir DIR --source control
# fixture = offline. control = fixture plus public HTTPS via the guest and loopback.
# prompt/dialog = live. Only the bot connection URL goes to the guest on stdin.
# No router access, host mounts, persistent profiles, TUN devices or configuration changes.
# --transfer (prompt or dialog only): after the control and the profiles are checked, the first Trojan link that passed
# every check goes to the clipboard for one paste into the router's web page; a dialog names the exit address to expect;
# the clipboard is cleared when the dialog closes, also on Cancel or Ctrl+C (unless it was changed meanwhile). The link
# and the address come back on the guest's error stream and stay in memory: never in a file, the log or an argument.
# A clipboard manager or Universal Clipboard can keep a copy: switch them off for the paste.
set +x
set -euo pipefail
umask 077
root=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=mac/lib-field.sh
. "$root/mac/lib-field.sh"
p_def vm --vm req name - "dedicated arm64 Lima instance with Python 3 and curl"
p_def kit --kit req dir - "router APK kit folder"
p_def log_dir --log-dir req logdir - "private folder for the sanitized result"
p_def source_mode --source req 'enum:fixture|control|prompt|dialog' - "input mode (only prompt and dialog use Duality)"
p_def transfer --transfer bool - - "hand one passing Trojan link to the clipboard (prompt or dialog only)"
p_parse "$@"
p_complete
if [ "$transfer" = 1 ]; then case "$source_mode" in prompt|dialog) ;; *) echo "error: --transfer needs --source prompt or dialog" >&2; exit 2 ;; esac; fi
stamp=$(date -u +%Y%m%d-%H%M%S)
f_begin duality-validate.sh 1.1 "$log_dir/EVIDENCE-duality-lima-$stamp.txt"
cid='' guest_dir='' stage=setup link='' exit_ip=''
guest() { limactl shell --tty=false --preserve-env=false --workdir=/ "$vm" "$@"; }
# The system's own programs by full path (a secret passes through them); the tests point these at stand-ins.
OSASCRIPT=${DUALITY_OSASCRIPT:-/usr/bin/osascript}; PBCOPY=${DUALITY_PBCOPY:-/usr/bin/pbcopy}; PBPASTE=${DUALITY_PBPASTE:-/usr/bin/pbpaste}
clear_clipboard() {   # only while it still holds our link: a later copy of the user's is not ours to remove
  [ -n "$link" ] || return 0
  if [ "$("$PBPASTE" 2>/dev/null)" = "$link" ]; then printf '' | "$PBCOPY"; echo "clipboard=cleared"; fi
  link=''
}
finish() {
  local rc=$?
  trap - EXIT INT TERM
  set +e
  clear_clipboard
  if [ -n "$cid" ]; then docker rm -f "$cid" >/dev/null 2>&1 || rc=3; fi
  if [[ "$guest_dir" =~ ^/tmp/duality\.[a-zA-Z0-9]+$ ]]; then
    guest sh -c 'rm -f "$1/sing-box" "$1/worker.py" "$1/musl" "$1/libgcc_s.so.1" && rmdir "$1"' sh "$guest_dir" </dev/null >/dev/null 2>&1 || rc=3
  fi
  echo "End:        $(date -u +%Y-%m-%dT%H:%M:%SZ) UTC"
  if [ "$rc" = 0 ]; then f_end "PASSED" 0; fi
  if [ "$rc" = 130 ]; then f_end "INCOMPLETE (interrupted)" 130; fi
  f_end "FAILED ($stage or cleanup)" "$rc"
}
trap finish EXIT
trap 'exit 130' INT TERM
[[ "$vm" != -* ]] || exit 2
apk=podkop-engine_1.14.6-r30_openwrt_aarch64_cortex-a53.apk
expected=44cf678679a4185739ae63940dff2e0229fb178e0eaca75877aa9cc982fb03d5
[[ "$(shasum -a 256 < "$kit/$apk" | awk '{print $1}')" = "$expected" ]] || exit 3
stage=guest
guest_dir=$(guest sh -ec 'test "$(uname -m)" = aarch64; command -v curl >/dev/null; python3 -Ic "import os; assert hasattr(os, \"memfd_create\")"; mktemp -d /tmp/duality.XXXXXXXX' </dev/null)
[[ "$guest_dir" =~ ^/tmp/duality\.[a-zA-Z0-9]+$ ]] || exit 3
stage=unpack
# Docker handles the public APK only. The container is gone before any private input.
cid=$(docker run -d --pull=never --network none --security-opt no-new-privileges \
  --label vpn-ninja-test=1 openwrt/rootfs:aarch64_generic-25.12.6 /bin/sh -c 'sleep 600')
docker cp "$kit/$apk" "$cid:/tmp/engine.apk" >/dev/null
docker exec "$cid" sh -ec 'mkdir /x; apk extract --allow-untrusted --destination /x /tmp/engine.apk >/dev/null; cat /x/usr/bin/sing-box' |
  guest sh -ec 'cat > "$1/sing-box"; chmod 700 "$1/sing-box"' sh "$guest_dir"
# The OpenWrt executable expects musl. Use its own loader without installing it on Ubuntu.
docker exec "$cid" cat /lib/ld-musl-aarch64.so.1 |
  guest sh -ec 'cat > "$1/musl"; chmod 700 "$1/musl"' sh "$guest_dir"
docker exec "$cid" sh -ec 'cat /lib/libgcc_s.so.1 2>/dev/null || cat /usr/lib/libgcc_s.so.1' |
  guest sh -ec 'cat > "$1/libgcc_s.so.1"' sh "$guest_dir"
docker rm -f "$cid" >/dev/null
cid=
stage=engine
guest sh -ec 'cd "$1"; cat > worker.py; ./musl --library-path . ./sing-box version | grep -q "1.14.6-pdk"' sh "$guest_dir" < "$root/mac/duality_validate.py"
echo "Lima arm64, verified kit podkop-engine 1.14.6-r30"
worker() {   # MODE [transfer]; its error stream is the private one (discarded unless a link is expected on it)
  guest sh -ec 'cd "$1"; shift; ulimit -c 0; exec python3 -I -B -u worker.py "$@"' sh "$guest_dir" "$@"
}
subscription() {
  local link
  if [ "$source_mode" = dialog ]; then
    "$OSASCRIPT" -e 'text returned of (display dialog "Paste only Your connection link from the Duality bot. It will be used once inside Lima." with title "VPN Ninja · Duality validation" default answer "" with hidden answer buttons {"Cancel", "Validate"} default button "Validate" cancel button "Cancel" giving up after 300)' 2>/dev/null
  else
    printf 'Duality connection link (hidden): ' >/dev/tty
    IFS= read -rs link </dev/tty
    echo >/dev/tty
    printf '%s\n' "$link"
  fi
}
deliver() {   # the link to the clipboard, a dialog until the paste is done, then cleared
  printf '%s' "$link" | "$PBCOPY"
  echo "clipboard=holds one passing link"
  printf 'display dialog "%s" with title "VPN Ninja · one paste" buttons {"Cancel", "Done"} default button "Done" cancel button "Cancel" giving up after 600\n' \
    "One passing link is on the clipboard.\\n\\nRouter page: Services, Podkop, main, Connection URL: replace it with the clipboard, check that only this field changed, Save & Apply.\\n\\nExit address to expect: $exit_ip\\n\\nPress Done to clear the clipboard." |
    "$OSASCRIPT" - > /dev/null 2>&1
}
stage=$source_mode
case "$source_mode" in
  fixture|control) worker "$source_mode" </dev/null 2>/dev/null ;;
  prompt|dialog)
    if [ "$transfer" != 1 ]; then subscription | worker live 2>/dev/null
    else
      exec 3>&1
      rc=0; private=$(subscription | worker live transfer 2>&1 1>&3) || rc=$?
      exec 3>&-
      [ "$rc" = 0 ] || exit "$rc"
      stage=transfer
      link=$(printf '%s\n' "$private" | sed -n 's/^PRIVATE-LINK=\(trojan:\/\/.*\)$/\1/p' | head -n 1)
      exit_ip=$(printf '%s\n' "$private" | sed -n 's/^PRIVATE-EXIT=\([0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}\)$/\1/p' | head -n 1)
      unset private
      [ -n "$link" ] && [ -n "$exit_ip" ] || exit 3
      deliver
      clear_clipboard
    fi ;;
esac
