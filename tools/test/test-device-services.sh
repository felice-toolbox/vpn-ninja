#!/usr/bin/env bash
# shellcheck disable=SC2016  # the check expressions are evaluated later by check(), on purpose
# Test for mac/device-services.sh: stubs ssh on PATH (a fake BusyBox device: ps with kernel threads and a {Name}
# process, /proc/net tables with a TCP listener, a TCP connection that is not listening, UDP and IPv6 sockets),
# needs no network or credentials, writes only under a temporary directory. Cases: everything off as expected, a
# process and a port that should be off (NOT AS EXPECTED, exit 1), an established connection not read as listening,
# a vendor command line (NO SHELL, exit 3), no connection (exit 4), a bad port (exit 2), an ssh that reads standard
# input (never needed: every remote command runs with -n), a device without sed, and socket tables that cannot be read
# (v1.0 then called every port closed, 2026-12-21).
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
script="$root/mac/device-services.sh"
tmp=$(mktemp -d) || { echo "error: mktemp failed" >&2; exit 2; }
export VPN_SSH_SESSION_DIR="$tmp/sess"
trap 'rm -rf -- "$tmp"' EXIT
fails=0
mkdir -p "$tmp/bin"

cat > "$tmp/bin/ssh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "ssh \$*" >> "$tmp/calls"
args=("\$@"); cmd="\${args[\${#args[@]}-1]}"
case " \$* " in *" -O check "*) exit 1 ;; *" -fN "*) exit "\${STUB_CONNECT:-0}" ;; esac
case " \$* " in *" -n "*) ;; *) cat > /dev/null ;; esac
case "\$cmd" in
  'echo VPN-SH-OK') if [ "\${STUB_MODE:-}" = cli ]; then echo "D-Link CLI>"; else echo VPN-SH-OK; fi ;;
  ps) cat <<'PS'
  PID USER       VSZ STAT COMMAND
    1 root      4620 S    /sbin/d_init
    2 root         0 SW   [kthreadd]
  865 root      8308 S    {Deuteron} deuteron
 1075 root      8864 S    anweb -I 28 -m 80,443s
 1559 nobody    1596 S    dnsmasq --conf-file=/tmp/dnsmasq.conf
PS
      [ "\${STUB_MODE:-}" = dirty ] && echo " 1475 root      1680 S    wscd -start -c /var/wsc.conf" || true ;;
  *sed*) echo "sh: sed: not found" >&2 ;;   # like the real device (BusyBox without sed, 2026-12-21)
  for*) [ "\${STUB_MODE:-}" = notables ] && exit 0
      cat <<'NET'
== tcp
  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
   0: 00000000:0050 00000000:0000 0A 00000000:00000000 00:00000000 00000000     0        0 1
   1: 00000000:0016 00000000:0000 0A 00000000:00000000 00:00000000 00000000     0        0 6
   2: 0100A8C0:1F90 0200A8C0:D431 01 00000000:00000000 00:00000000 00000000     0        0 2
== tcp6
  sl  local_address                         remote_address                        st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
   0: 00000000000000000000000000000000:01BB 00000000000000000000000000000000:0000 0A 0:0 00:0 0 0 0 3
== udp
  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode  ref pointer drops
   0: 00000000:0035 00000000:0000 07 00000000:00000000 00:00000000 00000000     0        0 4
NET
      [ "\${STUB_MODE:-}" = dirty ] && echo "   1: 00000000:076C 00000000:0000 07 0:0 00:0 0 0 0 5" || true ;;
  *) echo "unexpected: \$cmd" ;;
esac
EOF
chmod +x "$tmp/bin/ssh"

run() {   # $1 = expected exit code, $2 = stub mode/env, rest = extra arguments; sets $rc and $logf
  local want="$1" envv="$2"; shift 2
  rm -rf "$tmp/out"; : > "$tmp/calls"; rc=0
  env "$envv" PATH="$tmp/bin:$PATH" P_NONINTERACTIVE=1 bash "$script" --host 192.0.2.1 --known-hosts "$tmp/kh" \
    --log-dir "$tmp/out" "$@" > "$tmp/stdout" 2>&1 < /dev/null || rc=$?
  # shellcheck disable=SC2034  # read by the check expressions below
  logf=$(find "$tmp/out" -name 'EVIDENCE-device-services-*.txt' 2>/dev/null | head -n 1)
  [[ "$rc" -eq "$want" ]]
}
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

run 0 STUB_MODE=clean --expect-stopped "miniupnpd wscd tr069" --expect-closed "1900 8999 23" || true
check "clean device: AS EXPECTED, exit 0" '[[ $rc -eq 0 ]] && grep -q "^Status:     AS EXPECTED (6 checks)" "$logf"'
check "listeners decoded: tcp 80, tcp6 443, udp 53" 'grep -q "tcp 80$" "$logf" && grep -q "tcp6 443$" "$logf" && grep -q "udp 53$" "$logf"'
check "an established connection is not a listener" '! grep -q "tcp 8080$" "$logf"'
check "kernel threads left out, {Name} process shown" '! grep -q kthreadd "$logf" && grep -q "{Deuteron} deuteron" "$logf"'
check "every remote command with -n" '! grep -v -E " -O check | -fN " "$tmp/calls" | grep -v -q -- " -n "'

run 1 STUB_MODE=dirty --expect-stopped "miniupnpd wscd" --expect-closed "1900 8999" || true
check "a running process and an open port: NOT AS EXPECTED, exit 1" '[[ $rc -eq 1 ]] && grep -q "^Status:     NOT AS EXPECTED (2 of 4)" "$logf"'
check "the running process is named" 'grep -q "RUNNING  wscd" "$logf"'
check "the open port is named with its protocol" 'grep -q "OPEN     port 1900 (udp)" "$logf"'

run 1 STUB_MODE=notables --expect-closed "1900" || true
check "socket tables unreadable: ports not judged, exit 1" '[[ $rc -eq 1 ]] && grep -q "UNREADABLE" "$logf" && ! grep -q "closed   port 1900" "$logf"'

run 3 STUB_MODE=cli --expect-stopped wscd || true
check "vendor command line: NO SHELL, exit 3" '[[ $rc -eq 3 ]] && grep -q "^Status:     NO SHELL" "$logf"'

run 4 STUB_CONNECT=255 --expect-stopped wscd || true
check "no connection: exit 4" '[[ $rc -eq 4 ]] && grep -q "^Status:     NO CONNECTION" "$logf"'

run 2 STUB_MODE=clean --expect-closed "80x" || true
check "a port that is not a number: exit 2" '[[ $rc -eq 2 ]]'

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
