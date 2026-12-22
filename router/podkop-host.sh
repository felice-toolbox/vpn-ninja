#!/bin/sh
# podkop-host.sh v1.1 - the server address inside Podkop's links: show it, or replace one address with another.
# POSIX sh, not bash: it runs on the router. For a server whose address was blocked and that came back on a new
# address with the same setup (same keys and IDs; D-34): only the address in the links changes, nothing else.
#   bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-host.sh -- --show
#   bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-host.sh -- --replace 198.51.100.9
# --show     read-only: per link setting (a section's proxy_string, urltest_proxy_links, selector_proxy_links) the
#            scheme, address and port of each link; never the rest of a link. Lines: HOST <setting> <scheme> <addr> <port>.
# --replace NEW [--from OLD]   every link on the old address gets NEW (the "@OLD:" part only: the camouflage name and
#            every other parameter stay). The old address is found by itself when exactly one IPv4 address is in use in
#            Podkop's links (links by host name, such as a web host's front, are never chosen); with two or more it
#            refuses and lists them: name one with --from. Podkop restarted once (not while the MODE switch pauses the
#            VPN: then on resume). Refuses while the settings storage is not ready or unsaved changes are pending
#            (LESSONS L68). NEW already the one address in use: UNCHANGED. --from not in use: NOT FOUND, nothing written.
# v1.1: --replace NEW (the user, 2026-12-22: passing the old address is not convenient); v1.0 took OLD and NEW.
# Addresses: IPv4 or a host name; IPv6 links are not handled (refused).
# Exit: 0 shown / replaced / unchanged, 1 refused, not found or failed, 2 wrong usage or Podkop not installed.
# Tested by tools/test/test-podkop-host.sh (OpenWrt container).

MARK=/etc/mode-switch.paused
action=""; old=""; new=""
while [ $# -gt 0 ]; do
  case "$1" in
    --show) action=show ;;
    --replace) action=replace; new="${2:-}"; [ $# -ge 2 ] && shift ;;
    --from) old="${2:-}"; [ $# -ge 2 ] && shift ;;
    *) echo "error: unknown option '$1' (accepted: --show, --replace NEW [--from OLD])"; exit 2 ;;
  esac
  shift
done
[ -n "$action" ] || { echo "error: give --show or --replace NEW [--from OLD]"; exit 2; }
[ -x /usr/bin/podkop ] || { echo "error: Podkop is not installed (Router setup step 5)"; exit 2; }
end() { echo; echo "Status:     $1"; echo "==== END ===="; exit "$2"; }
okaddr() { case "$1" in ""|*[!A-Za-z0-9.-]*|.*|*.|-*|*..*) return 1 ;; esac; return 0; }
if [ "$action" = replace ]; then
  okaddr "$new" || { echo "error: NEW '$new' is not an IPv4 address or host name"; exit 2; }
  [ -z "$old" ] || okaddr "$old" || { echo "error: --from '$old' is not an IPv4 address or host name"; exit 2; }
fi
echo "==== EVIDENCE ===="
echo "Script:     router/podkop-host.sh v1.0 ($action)"
echo "Time:       $(date -u +%Y-%m-%dT%H:%M:%SZ) UTC"

settings() { uci -q show podkop | cut -d= -f1 | grep -E '^podkop\.[A-Za-z0-9_]+\.(proxy_string|urltest_proxy_links|selector_proxy_links)$'; }
hostof() { sed -n 's#^\([a-z0-9]*\)://[^@]*@\([^:/?#@]*\):\([0-9]*\).*#\1 \2 \3#p'; }   # scheme addr port, nothing else
show() {
  for s in $(settings); do
    for l in $(uci -q get "$s"); do echo "HOST ${s#podkop.} $(printf '%s\n' "$l" | hostof)"; done
  done
}

if [ "$action" = show ]; then
  show
  end SHOWN 0
fi

state=$(readlink /overlay/.fs_state 2>/dev/null || cat /overlay/.fs_state 2>/dev/null || echo "?")
[ "$state" = 2 ] || { echo "  the settings storage is not ready (state $state): a change now would be lost; wait and run again"; end "REFUSED (storage not ready)" 1; }
[ -z "$(uci changes podkop 2>/dev/null)" ] || { echo "  Podkop has unsaved changes (from the browser?): revert them first (uci revert podkop)"; end "REFUSED (unsaved changes)" 1; }

if [ -z "$old" ]; then   # v1.1: the one IPv4 address in use is the old one
  inuse=$(show | awk '{print $4}' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | sort -u)
  count=$(printf '%s\n' "$inuse" | grep -c .)
  if [ "$count" -eq 0 ]; then echo "  no link uses an IPv4 address"; show; end "NOT FOUND (no address in use)" 1; fi
  if [ "$count" -gt 1 ]; then
    echo "  $count server addresses are in use; say which one to replace with --from:"
    for a in $inuse; do echo "    --from $a   ($(show | awk -v a="$a" '$4 == a {n++} END {print n}') links)"; done
    show; end "REFUSED ($count addresses in use: name one with --from)" 1
  fi
  old="$inuse"
fi
if [ "$old" = "$new" ]; then echo "  $new is already the address in use"; show; end "UNCHANGED" 0; fi
oldre=$(printf '%s' "$old" | sed 's/\./\\./g')
n=0
for s in $(settings); do
  vals=$(uci -q get "$s"); hit=0; out=""
  for l in $vals; do
    case "$l" in *"@$old:"*) l=$(printf '%s\n' "$l" | sed "s#@$oldre:#@$new:#"); hit=1; n=$((n + 1)) ;; esac
    out="$out $l"
  done
  [ "$hit" = 1 ] || continue
  case "$s" in
    *.proxy_string) uci set "$s=${out# }" ;;                                    # an option: one link
    *) uci -q delete "$s"; for l in $out; do uci add_list "$s=$l"; done ;;    # a list (*_proxy_links), order kept
  esac
  echo "  ${s#podkop.}: address replaced"
done
[ "$n" -gt 0 ] || { echo "  no link uses $old"; show; end "NOT FOUND ($old)" 1; }
uci commit podkop || end "FAILED (uci commit)" 1
sync
if [ -f "$MARK" ]; then
  echo "  the VPN is paused by the MODE switch: Podkop not restarted; the new address applies when it is resumed"
else
  /etc/init.d/podkop restart >/dev/null 2>&1 || end "FAILED (Podkop did not restart)" 1
  echo "  Podkop restarted"
fi
show
end "REPLACED ($n links: $old -> $new)" 0
