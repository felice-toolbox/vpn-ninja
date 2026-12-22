#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2034,SC2054,SC2029,SC2016  # parameters are set by p_def/p_complete (lib/params.sh) and
# P_SUMMARY_QUIET is read there; the commas are inside one ssh option value; remote commands are built here, and $f
# expands on the device, on purpose
# device-services.sh v1.1 - read-only: which services run on a Linux-based device and which ports it listens on, over
# SSH, and whether the ones that should be off are off (first use: DLINK-TW11 after its cleanup, 2026-12-21).
#
# Reads the process list (ps) and the listening sockets (/proc/net/tcp, tcp6, udp, udp6: no netstat needed) over one
# SSH connection, prints both, then one verdict per expectation:
#   --expect-stopped "NAME ..."   no process whose command name is NAME runs (e.g. miniupnpd wscd tr069 telnetd)
#   --expect-closed "PORT ..."    nothing listens on PORT, TCP or UDP (e.g. 1900 8999 23)
# What a process list cannot show (a firewall rule such as remote web access, a setting read only at some event)
# is out of its reach: check those in the device's own settings.
# Writes <log-dir>/EVIDENCE-device-services-<time>.txt.
#
# Usage:  bash mac/device-services.sh --host 192.168.0.1 [--user admin] --known-hosts FILE --log-dir DIR \
#           [--expect-stopped "miniupnpd wscd"] [--expect-closed "1900 8999"]
# Time: about 10 seconds.
# Exit: 0 AS EXPECTED, 1 NOT AS EXPECTED, 2 wrong usage, 3 NO SHELL, 4 NO CONNECTION.
# Tested by tools/test/test-device-services.sh (stub ssh).
# v1.1: the socket tables are read with cat only (v1.0 used sed, which DLINK-TW11's BusyBox lacks: no table came
#       back and every port was called closed, 2026-12-21); ports are judged only when the tables were read and show
#       the SSH port this check is connected through, otherwise UNREADABLE.
set -u
root=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=mac/lib-field.sh
. "$root/mac/lib-field.sh"
p_def host        --host           req ip      -     "the device's address"
p_def user        --user           opt name    admin "login name on the device"
p_def known_hosts --known-hosts    req newfile -     "known-hosts file for the device"
p_def out_dir     --log-dir        req logdir  -     "folder for the log"
p_def stopped     --expect-stopped opt text    -     "process names that must not run, space-separated"
p_def closed      --expect-closed  opt text    -     "ports nothing may listen on, space-separated"
p_parse "$@"
P_SUMMARY_QUIET=1
p_complete
for p in $closed; do [[ "$p" =~ ^[0-9]+$ ]] && [ "$p" -le 65535 ] || { echo "error: --expect-closed: '$p' is not a port" >&2; exit 2; }; done
log="$out_dir/EVIDENCE-device-services-$(date -u +%Y%m%d-%H%M%S).txt"
f_begin device-services.sh 1.1 "$log" "device: $host"
sec() { printf '\n---- %s ----\n' "$1"; }

# shellcheck source=mac/lib-ssh-session.sh
. "$root/mac/lib-ssh-session.sh"
ssh_session_prepare || f_end "NO CONNECTION (session folder)" 4
opts=(-o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$known_hosts"
      -o ServerAliveInterval=15 -o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa
      -o KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 "${SSH_SESSION_OPTS[@]}")
target="$user@$host"
rsh() { ssh -n "${opts[@]}" "$target" "$1"; }   # one read-only command; -n: never reads our standard input
ssh_session_open "${opts[@]}" "$target" || { echo "  no SSH session to $target"; f_end "NO CONNECTION" 4; }
case "$(rsh 'echo VPN-SH-OK' 2>/dev/null || true)" in
  *VPN-SH-OK*) ;;
  *) echo "  the device gave no Linux shell"; f_end "NO SHELL" 3 ;;
esac

sec "Running programs (kernel threads left out)"
procs=$(rsh 'ps' 2>/dev/null | awk 'NR > 1 && $0 !~ /\[.*\]$/ { c = ""; for (i = 5; i <= NF; i++) c = c (i > 5 ? " " : "") $i; print c }' || true)
names=$(printf '%s\n' "$procs" | awk 'NF { n = $1; if (n ~ /^\{/) n = $2; sub(/^.*\//, "", n); print n }' | sort -u)
printf '%s\n' "$procs" | sed '/^$/d; s/^/  /' | cut -c1-110

sec "Listening ports"
socks=$(rsh 'for f in tcp tcp6 udp udp6; do [ -r /proc/net/$f ] && { echo "== $f"; cat /proc/net/$f; }; done' 2>/dev/null || true)
# "== proto" opens each table; tcp: state 0A = LISTEN; udp: every bound socket. Local address is field 2 (hex ADDR:PORT).
ports=$(printf '%s\n' "$socks" | awk '$1 == "==" { pr = $2; next } pr != "" && $1 ~ /^[0-9]+:$/ {
          split($2, a, ":"); if (pr ~ /^tcp/ && $4 != "0A") next; print pr, a[2] }' |
        while read -r proto hex; do echo "$proto $((16#$hex))"; done | sort -u -k2,2n -k1,1)
printf '%s\n' "$ports" | sed '/^$/d; s/^/  /'
readable=1   # this check is connected through SSH on port 22: a table without that listener was not read
printf '%s\n' "$ports" | grep -q -E '^tcp6? 22$' || { readable=0; echo "  UNREADABLE: the socket tables came back without the SSH listener this check uses"; }

sec "Expected off"
bad=0; checked=0
for n in $stopped; do
  checked=$((checked + 1))
  if printf '%s\n' "$names" | grep -q -x -F -- "$n"; then echo "  RUNNING  $n"; bad=$((bad + 1)); else echo "  stopped  $n"; fi
done
for p in $closed; do
  checked=$((checked + 1))
  if [ "$readable" = 0 ]; then echo "  UNKNOWN  port $p (tables unreadable)"; bad=$((bad + 1)); continue; fi
  hit=$(printf '%s\n' "$ports" | awk -v p="$p" '$2 == p { print $1 }' | tr '\n' ' ' | sed 's/ $//')
  if [ -n "$hit" ]; then echo "  OPEN     port $p ($hit)"; bad=$((bad + 1)); else echo "  closed   port $p"; fi
done
[ "$checked" -gt 0 ] || echo "  nothing to check (no --expect-stopped or --expect-closed)"
if [ "$bad" -eq 0 ]; then f_end "AS EXPECTED ($checked checks)" 0; else f_end "NOT AS EXPECTED ($bad of $checked)" 1; fi
