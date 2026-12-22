#!/usr/bin/env bash
# shellcheck disable=SC2016  # the check expressions are evaluated later by check(), on purpose
# Test for mac/device-snapshot.sh: stubs ssh on PATH (a fake device with two flash partitions and a small file tree),
# needs no network or credentials, writes only under a temporary directory. Cases: a full snapshot (partitions saved
# whole with matching MD5, file tree, checksums, COMPLETE, only read-only commands sent), a short partition read
# (PARTIAL, exit 1, the rest still saved), a vendor command line instead of a shell (NO SHELL, exit 3), no connection
# (exit 4), a missing parameter (exit 2), a device whose md5sum and tar exist only inside busybox (2026-12-21), and an
# ssh that reads standard input (v1.0 lost every partition after the first to it, 2026-12-21).
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
script="$root/mac/device-snapshot.sh"
tmp=$(mktemp -d) || { echo "error: mktemp failed" >&2; exit 2; }
export VPN_SSH_SESSION_DIR="$tmp/sess"
trap 'rm -rf -- "$tmp"' EXIT
fails=0

mkdir -p "$tmp/bin" "$tmp/dev" "$tmp/fs/etc" "$tmp/fs/usr"
head -c 4096 /dev/zero | LC_ALL=C tr '\0' 'b' > "$tmp/dev/mtd0"   # "boot", 0x1000 bytes
head -c 8192 /dev/zero | LC_ALL=C tr '\0' 'f' > "$tmp/dev/mtd1"   # "linux fs", 0x2000 bytes
echo "NAME: TEST_DEVICE" > "$tmp/fs/etc/version"; echo "x" > "$tmp/fs/usr/tool"

cat > "$tmp/bin/ssh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "ssh \$*" >> "$tmp/calls"
args=("\$@"); cmd="\${args[\${#args[@]}-1]}"
case " \$* " in *" -O check "*) exit 1 ;; *" -fN "*) exit "\${STUB_CONNECT:-0}" ;; esac
case " \$* " in *" -n "*) ;; *) cat > /dev/null ;; esac   # like real ssh: without -n it reads (and swallows) standard input
case "\$cmd" in
  'echo VPN-SH-OK; id') if [ "\${STUB_MODE:-}" = cli ]; then echo "D-Link CLI>"; else echo VPN-SH-OK; echo "uid=0(root)"; fi ;;
  'cat /proc/mtd'*) printf 'dev:    size   erasesize  name\nmtd0: 00001000 00001000 "boot"\nmtd1: 00002000 00001000 "linux fs"\n' ;;
  *'cat /dev/mtd0'*) cat "$tmp/dev/mtd0" ;;
  *'cat /dev/mtd1'*) if [ "\${STUB_MODE:-}" = short ]; then head -c 100 "$tmp/dev/mtd1"; echo "read error" >&2; exit 1; else cat "$tmp/dev/mtd1"; fi ;;
  'command -v md5sum'|'command -v tar') if [ "\${STUB_MODE:-}" = busybox ]; then exit 1; else echo /bin/x; fi ;;
  'busybox md5sum --help'|'busybox tar --help') [ "\${STUB_MODE:-}" = busybox ] || exit 1 ;;   # present applets answer with their usage, exit 0
  *'md5sum /dev/mtd'*) n=\${cmd##*/dev/mtd}; n=\${n%%[!0-9]*}; echo "\$(md5 -q "$tmp/dev/mtd\$n" 2>/dev/null || md5sum "$tmp/dev/mtd\$n" | cut -d' ' -f1)  /dev/mtd\$n" ;;
  'ls -A /') printf 'etc\nproc\ntmp\nusr\nsys\ndev\n' ;;
  'cd / && tar -cf - '*|'cd / && busybox tar -cf - '*) cd "$tmp/fs" && tar -cf - etc usr ;;
  *) echo "output of: \$cmd" ;;
esac
EOF
chmod +x "$tmp/bin/ssh"

run() {   # $1 = expected exit code, then env assignments for the stub; sets $rc, $logf, $snapd
  local want="$1"; shift
  rm -rf "$tmp/out"; : > "$tmp/calls"; rc=0
  env "$@" PATH="$tmp/bin:$PATH" P_NONINTERACTIVE=1 bash "$script" --host 192.0.2.1 --known-hosts "$tmp/kh" --out "$tmp/out" > "$tmp/stdout" 2>&1 < /dev/null || rc=$?
  # shellcheck disable=SC2034  # read by the check expressions below
  logf=$(find "$tmp/out" -name 'EVIDENCE-device-snapshot-*.txt' 2>/dev/null | head -n 1)
  # shellcheck disable=SC2034
  snapd=$(find "$tmp/out" -maxdepth 1 -type d -name 'snapshot-*' 2>/dev/null | head -n 1)
  [[ "$rc" -eq "$want" ]]
}
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

run 0 STUB_MODE=full || true
check "full snapshot exits 0, COMPLETE" '[[ $rc -eq 0 ]] && grep -q "^Status:     COMPLETE" "$logf"'
check "partition 0 saved whole" 'cmp -s "$snapd/mtd/mtd0-boot.bin" "$tmp/dev/mtd0"'
check "partition name made safe, saved whole" 'cmp -s "$snapd/mtd/mtd1-linux_fs.bin" "$tmp/dev/mtd1"'
check "MD5 compared with the device" '[[ $(grep -c "MD5 matches the device" "$logf") -eq 2 ]]'
check "file tree saved" 'tar -tf "$snapd/files.tar" | grep -q "etc/version"'
check "proc, sys, dev, tmp left out" '! grep -E "tar -cf - .*(proc|sys|dev|tmp)" "$tmp/calls"'
check "info.txt written" 'grep -q "===== cat /proc/version =====" "$snapd/info.txt"'
check "no password file printed" '! grep -q "cat /etc/shadow" "$tmp/calls"'
check "SHA256SUMS covers every file" '[[ $(wc -l < "$snapd/SHA256SUMS") -eq $(find "$snapd" -type f ! -name SHA256SUMS | wc -l) ]]'
check "no command writes on the device" '! grep -E "(^| )(rm|mv|dd of|mtd write|flash|reboot|nvram set|echo .*>) " "$tmp/calls"'
check "old SSH algorithms allowed for this connection" 'grep -q "HostKeyAlgorithms=+ssh-rsa" "$tmp/calls"'

run 0 STUB_MODE=busybox || true
check "busybox-only device: COMPLETE" '[[ $rc -eq 0 ]] && grep -q "^Status:     COMPLETE" "$logf"'
check "busybox md5sum used for both partitions" '[[ $(grep -c "MD5 matches the device" "$logf") -eq 2 ]] && grep -q "busybox md5sum /dev/mtd1" "$tmp/calls"'
check "busybox tar used for the file tree" 'tar -tf "$snapd/files.tar" | grep -q "etc/version"'

run 1 STUB_MODE=short || true
check "short partition read: PARTIAL, exit 1" '[[ $rc -eq 1 ]] && grep -q "^Status:     PARTIAL" "$logf"'
check "the short read is named with its sizes" 'grep -q "mtd1 (linux fs): 100 of 8192 bytes" "$logf"'
check "the other partition and the files are still saved" 'cmp -s "$snapd/mtd/mtd0-boot.bin" "$tmp/dev/mtd0" && [[ -s "$snapd/files.tar" ]]'

run 3 STUB_MODE=cli || true
check "vendor command line: NO SHELL, exit 3" '[[ $rc -eq 3 ]] && grep -q "^Status:     NO SHELL" "$logf"'
check "nothing read without a shell" '! grep -q "cat /dev/mtd" "$tmp/calls"'

run 4 STUB_CONNECT=255 || true
check "no connection: exit 4" '[[ $rc -eq 4 ]] && grep -q "^Status:     NO CONNECTION" "$logf"'

rc=0; P_NONINTERACTIVE=1 bash "$script" --host 192.0.2.1 --known-hosts "$tmp/kh" > /dev/null 2>&1 < /dev/null || rc=$?
check "missing --out: exit 2" '[[ $rc -eq 2 ]]'

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
