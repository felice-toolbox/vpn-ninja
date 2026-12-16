#!/usr/bin/env bash
# shellcheck disable=SC2154  # set by lib/params.sh
# v1.0. Validate an authorized subscription in a dedicated, running arm64 Linux Lima VM.
# Example: bash mac/duality-validate.sh --vm vpn-ninja-duality --kit DIR --log-dir DIR --source control
# fixture = offline. control = fixture plus public HTTPS via the guest and loopback.
# prompt/dialog = live. Only the bot connection URL goes to the guest on stdin.
# No router access, host mounts, persistent profiles, TUN devices or configuration changes.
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
p_parse "$@"
p_complete
stamp=$(date -u +%Y%m%d-%H%M%S)
f_begin duality-validate.sh 1.0 "$log_dir/EVIDENCE-duality-lima-$stamp.txt"
cid='' guest_dir='' stage=setup
guest() { limactl shell --tty=false --preserve-env=false --workdir=/ "$vm" "$@"; }
finish() {
  local rc=$?
  trap - EXIT INT TERM
  set +e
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
worker() {
  guest sh -ec 'cd "$1"; ulimit -c 0; exec python3 -I -B -u worker.py "$2"' sh "$guest_dir" "$1" 2>/dev/null
}
subscription() {
  local link
  if [ "$source_mode" = dialog ]; then
    /usr/bin/osascript -e 'text returned of (display dialog "Paste only Your connection link from the Duality bot. It will be used once inside Lima." with title "VPN Ninja · Duality validation" default answer "" with hidden answer buttons {"Cancel", "Validate"} default button "Validate" cancel button "Cancel" giving up after 300)' 2>/dev/null
  else
    printf 'Duality connection link (hidden): ' >/dev/tty
    IFS= read -rs link </dev/tty
    echo >/dev/tty
    printf '%s\n' "$link"
  fi
}
stage=$source_mode
case "$source_mode" in
  fixture|control) worker "$source_mode" </dev/null ;;
  prompt|dialog) subscription | worker live ;;
esac
