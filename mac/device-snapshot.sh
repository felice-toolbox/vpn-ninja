#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2034,SC2054,SC2029,SC2094  # parameters are set by p_def/p_complete (lib/params.sh) and P_SUMMARY_QUIET
# is read there; the commas are inside one ssh option value; remote commands are built here on purpose; SHA256SUMS is
# excluded from the find that feeds it
# device-snapshot.sh v1.1 - read-only: a full copy of a Linux-based device's storage over SSH, for history and for a
# later comparison with a standard firmware (first use: DLINK-TW11 before leaving its operator firmware, 2026-12-21).
#
# Over one SSH connection (the password asked once, mac/lib-ssh-session.sh) it saves into <out>/snapshot-<time>/:
#   info.txt     what the device says about itself: kernel, partitions (/proc/mtd), mounts, version files, processes,
#                listening ports, start-up and scheduled jobs (no password file is printed);
#   mtd/         every flash partition listed in /proc/mtd, raw (cat of /dev/mtdNro or /dev/mtdN), its size checked
#                against /proc/mtd and its MD5 compared with the device's own md5sum when the device has one;
#   files.tar    the live file tree (every top-level folder except proc, sys, dev and tmp) when the device has tar,
#                otherwise files-list.txt (ls -laR of the same folders);
#   SHA256SUMS   of everything above.
# Nothing on the device is written: every remote command only reads. The snapshot holds the device's passwords and
# keys (in its partitions and files): keep it in the private folder and seal it.
# Old SSH servers (dropbear on operator firmware) need ssh-rsa and SHA-1 key exchange: allowed for this connection only.
# Writes <out>/EVIDENCE-device-snapshot-<time>.txt.
#
# Usage:  bash mac/device-snapshot.sh --host 192.168.1.1 [--user admin] --known-hosts FILE --out DIR
# Time: a few minutes (128 MB of flash at the device's speed).
# Exit: 0 COMPLETE, 1 PARTIAL (something could not be read; the log says what), 2 wrong usage,
#       3 NO SHELL (SSH works but gives no Linux shell), 4 NO CONNECTION.
# Tested by tools/test/test-device-snapshot.sh (stub ssh).
# v1.1: ssh -n (v1.0's ssh read the partition list from standard input and swallowed it: one partition of eleven
#       saved, 2026-12-21, DLINK-TW11); md5sum and tar also through busybox (that device has them only there);
#       PARTIAL unless every listed partition is saved.
set -u
root=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=mac/lib-field.sh
. "$root/mac/lib-field.sh"
p_def host        --host        req ip      -     "the device's address"
p_def user        --user        opt name    admin "login name on the device"
p_def known_hosts --known-hosts req newfile -     "known-hosts file for the device (its key recorded on first contact)"
p_def out_dir     --out         req logdir  -     "folder for the snapshot and the log"
p_parse "$@"
P_SUMMARY_QUIET=1
p_complete
stamp=$(date -u +%Y%m%d-%H%M%S)
log="$out_dir/EVIDENCE-device-snapshot-$stamp.txt"
snap="$out_dir/snapshot-$stamp"
f_begin device-snapshot.sh 1.1 "$log" "device: $host"
echo "Snapshot:   $snap"
sec() { printf '\n---- %s ----\n' "$1"; }
problems=0
problem() { echo "  PROBLEM: $*"; problems=$((problems + 1)); }

# shellcheck source=mac/lib-ssh-session.sh
. "$root/mac/lib-ssh-session.sh"
ssh_session_prepare || f_end "NO CONNECTION (session folder)" 4
opts=(-o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$known_hosts"
      -o ServerAliveInterval=15 -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa
      -o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 "${SSH_SESSION_OPTS[@]}")
target="$user@$host"
rsh() { ssh -n "${opts[@]}" "$target" "$1"; }   # one read-only command on the device; -n: never reads our standard input
tool() {   # NAME -> how to call it on the device ("NAME" or "busybox NAME"), empty when it has neither
  if rsh "command -v $1" > /dev/null 2>&1; then
    echo "$1"
  elif rsh "busybox $1 --help" > /dev/null 2>&1; then   # a missing applet ends with "applet not found", exit 1
    echo "busybox $1"
  fi
}

sec "Connection"
if ! ssh_session_open "${opts[@]}" "$target"; then
  echo "  no SSH session to $target (address, SSH switched off on the device, or the password refused)"
  f_end "NO CONNECTION" 4
fi
shell=$(rsh 'echo VPN-SH-OK; id' 2>/dev/null || true)
case "$shell" in
  *VPN-SH-OK*) echo "  Linux shell: yes ($(printf '%s\n' "$shell" | sed -n 2p | LC_ALL=C tr -cd '[:print:]' | head -c 80))" ;;
  *) echo "  the device answered but gave no Linux shell (a vendor command line?): first 3 lines of its answer:"
     printf '%s\n' "$shell" | head -n 3 | LC_ALL=C tr -cd '[:print:]\n' | sed 's/^/    /'
     f_end "NO SHELL" 3 ;;
esac
mkdir -p "$snap/mtd" || f_end "PARTIAL (cannot create $snap)" 1

sec "What the device says about itself (info.txt)"
info_cmds=(
  'cat /proc/version' 'uname -a' 'cat /proc/cpuinfo' 'cat /proc/meminfo' 'cat /proc/mtd' 'cat /proc/partitions'
  'cat /proc/cmdline' 'mount' 'df' 'cat /VERSION' 'cat /etc/version' 'cat /etc/openwrt_release' 'id' 'uptime'
  'ps w' 'ps' 'netstat -lntu' 'ls -la /' 'ls -la /etc' 'ls -la /etc/init.d' 'cat /etc/inittab'
  'ls -la /etc/crontabs /var/spool/cron/crontabs' 'cat /etc/crontabs/*' 'cut -d: -f1,3,6,7 /etc/passwd'
  'busybox' 'ls -la /dev'
)
for c in "${info_cmds[@]}"; do
  { printf '\n===== %s =====\n' "$c"; rsh "$c 2>&1" || echo "(exit $?)"; } >> "$snap/info.txt" 2>&1   # a missing file is a finding, not a stop
done
echo "  ${#info_cmds[@]} commands, $(wc -l < "$snap/info.txt" | tr -d ' ') lines"

sec "Flash partitions (mtd/)"
mtdlist=$(rsh 'cat /proc/mtd' 2>/dev/null | awk '/^mtd[0-9]+:/ {n = $1; sub(/:$/, "", n); nm = $0; sub(/^[^"]*"/, "", nm); sub(/".*$/, "", nm); print n, $2, nm}' || true)
[ -n "$mtdlist" ] || problem "no partitions listed in /proc/mtd"
md5cmd=$(tool md5sum); saved=0; listed=$(printf '%s\n' "$mtdlist" | grep -c . || true)   # without md5sum on the device only the size is checked
while read -r dev hexsize name; do
  [ -n "$dev" ] || continue
  want=$((16#$hexsize)); safe=$(printf '%s' "$name" | LC_ALL=C tr -c 'A-Za-z0-9._-' '_'); f="$snap/mtd/$dev-$safe.bin"
  rc=0; rsh "if [ -e /dev/${dev}ro ]; then cat /dev/${dev}ro; else cat /dev/$dev; fi" > "$f" 2> "$f.err" || rc=$?
  got=$(wc -c < "$f" | tr -d ' '); line="  $dev ($name): $got of $want bytes"
  if [ "$rc" -ne 0 ] || [ "$got" -ne "$want" ]; then
    problem "${line# }, read exit $rc: $(head -c 120 "$f.err" | LC_ALL=C tr -cd '[:print:]')"; continue
  fi
  rm -f -- "$f.err"; saved=$((saved + 1))
  if [ -n "$md5cmd" ]; then
    rmd5=$(rsh "if [ -e /dev/${dev}ro ]; then $md5cmd /dev/${dev}ro; else $md5cmd /dev/$dev; fi" 2>/dev/null | awk '{print $1}' || true)
    lmd5=$(md5 -q "$f" 2>/dev/null || md5sum "$f" | awk '{print $1}')
    if [ "$rmd5" = "$lmd5" ]; then echo "$line, MD5 matches the device"; else problem "${line# }, MD5 differs (device ${rmd5:-none}, copy $lmd5)"; fi
  else
    echo "$line (size checked; the device has no md5sum)"
  fi
done <<< "$mtdlist"
[ "$saved" -eq "$listed" ] || problem "$saved of $listed partitions saved"

sec "Live file tree"
tops=$(rsh 'ls -A /' 2>/dev/null | grep -v -x -E 'proc|sys|dev|tmp' | tr '\n' ' ' || true)
if [ -z "$tops" ]; then
  problem "the top-level folder list is empty"
elif tarcmd=$(tool tar) && [ -n "$tarcmd" ]; then
  rc=0; rsh "cd / && $tarcmd -cf - $tops" > "$snap/files.tar" 2> "$snap/files.err" || rc=$?   # $tops: names from the device, split on purpose
  n=$(tar -tf "$snap/files.tar" 2>/dev/null | wc -l | tr -d ' ')
  echo "  files.tar: $n entries from: $tops"
  [ "$rc" -eq 0 ] || echo "  tar exit $rc (sockets and vanished files make tar complain; first lines in files.err)"
  [ "${n:-0}" -gt 0 ] || problem "files.tar is empty or unreadable"
else
  rsh "cd / && ls -laR $tops" > "$snap/files-list.txt" 2>&1 || true   # a listing only: the device has no tar
  echo "  no tar on the device: files-list.txt only ($(wc -l < "$snap/files-list.txt" | tr -d ' ') lines)"
fi

sec "Checksums"
( cd "$snap" && find . -type f ! -name SHA256SUMS | sort | xargs shasum -a 256 > SHA256SUMS )
echo "  $(wc -l < "$snap/SHA256SUMS" | tr -d ' ') files, $(du -sh "$snap" | cut -f1) in $snap"
echo "  The snapshot holds the device's passwords and keys: seal it (tools/private-lock.sh)."
if [ "$problems" -eq 0 ]; then f_end "COMPLETE" 0; else f_end "PARTIAL ($problems problems above)" 1; fi
