#!/bin/sh
# podkop-lists.sh v1.3 - which sites Podkop sends through the VPN (split routing, D-30): show them, or set them.
# POSIX sh, not bash: it runs on the router. From the computer (mac/routes.sh calls it):
#   bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-lists.sh -- --show
#   bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-lists.sh -- --apply --domains "a.com b.org" [--community youtube]
# --show   read-only: everything or split, paused by the MODE switch or not, Podkop's own lists (community), our list
#          file and every domain in it. Machine-readable lines: MODE, PAUSED, COMMUNITY <name>, FILE <path>, LIST <domain>.
# --apply  split routing with exactly these domains (written to /etc/podkop/vpn-domains.lst, one per line, Podkop's
#          local_domain_lists) plus Podkop's lists named by --community (default youtube, maintained by Podkop); removes
#          "Fully Routed IPs" (everything through the VPN); Podkop restarted only when something changed (not while the
#          MODE switch pauses the VPN: then it takes effect on resume). Refuses while the settings storage is not ready
#          or unsaved changes are pending. Running it again with the same values changes nothing.
# --all-except "ru"   the reverse rule (D-38): the whole LAN range goes into the VPN ("Fully Routed IPs") except names
#          ending in the given suffixes, which go direct through the exclusion section (Podkop 0.7.24 puts that rule
#          before the fully-routed one). The VPN lists are removed; the link, DNS and excluded devices stay.
# v1.3: --all-except (the user: all .ru direct, everything else through the VPN).
# v1.2: --direct-domains: a black list, sent direct even when a broader entry is on the VPN list (vk.com under com):
#       /etc/podkop/direct-domains.lst in a Podkop section vpnn_direct of type exclusion, whose rule Podkop 0.7.24 puts
#       before the VPN lists (configure_common_direct_route_rule); an empty black list removes the section (D-31).
# v1.1: a one-label suffix such as aws is accepted, as Podkop's own check does (AWS sign-in uses <region>.signin.aws);
#       an empty list is written (v1.0 failed on it: grep found no line, 2026-12-11 review).
# Exit: 0 shown / applied / unchanged, 1 refused or failed, 2 wrong usage or Podkop not installed.

LIST_FILE=/etc/podkop/vpn-domains.lst
DIRECT_FILE=/etc/podkop/direct-domains.lst   # the black list (v1.2)
DSEC=vpnn_direct                             # its Podkop section, type exclusion
MARK=/etc/mode-switch.paused
action=""; domains=""; direct=""; community="youtube"
while [ $# -gt 0 ]; do
  case "$1" in
    --show) action=show ;;
    --apply) action=apply ;;
    --all-except) action=all; shift; direct="${1:-}" ;;
    --domains) shift; domains="${1:-}" ;;
    --community) shift; community="${1:-}" ;;
    --direct-domains) shift; direct="${1:-}" ;;
    *) echo "error: unknown option '$1' (accepted: --show, --apply, --all-except, --domains, --direct-domains, --community)"; exit 2 ;;
  esac
  shift
done
[ -n "$action" ] || { echo "error: give --show, --apply or --all-except"; exit 2; }
if [ "$action" = all ] && [ -z "$(printf '%s' "$direct" | tr -d ' ')" ]; then echo "error: --all-except needs at least one suffix, e.g. \"ru\""; exit 2; fi
[ -x /usr/bin/podkop ] || { echo "error: Podkop is not installed (Router setup step 5)"; exit 2; }
end() { echo; echo "Status:     $1"; echo "==== END ===="; exit "$2"; }
echo "==== EVIDENCE ===="
echo "Script:     router/podkop-lists.sh v1.3 ($action)"
echo "Time:       $(date -u +%Y-%m-%dT%H:%M:%SZ) UTC"

show() {
  if [ -n "$(uci -q get podkop.main.fully_routed_ips)" ]; then echo "MODE everything"; else echo "MODE split"; fi
  if [ -f "$MARK" ]; then echo "PAUSED yes"; else echo "PAUSED no"; fi
  for c in $(uci -q get podkop.main.community_lists); do echo "COMMUNITY $c"; done
  for f in $(uci -q get podkop.main.local_domain_lists); do
    echo "FILE $f"
    [ -f "$f" ] && grep -v '^[[:space:]]*$' "$f" | sed 's/^/LIST /'
  done
  if [ "$(uci -q get "podkop.$DSEC.connection_type")" = exclusion ]; then
    for f in $(uci -q get "podkop.$DSEC.local_domain_lists"); do [ -f "$f" ] && grep -v '^[[:space:]]*$' "$f" | sed 's/^/DIRECT /'; done
  fi
}

if [ "$action" = show ]; then
  show
  end SHOWN 0
fi

# --apply: check the values first
for d in $domains $direct; do
  case "$d" in ""|.*|*.|*..*|-*|*[!a-z0-9.-]*) echo "error: '$d' is not a domain: lower-case letters, digits, dots and dashes only"; exit 2 ;; esac   # one label is allowed (aws), as in Podkop
done
for c in $community; do
  case "$c" in *[!a-z0-9_]*) echo "error: '$c' is not a Podkop list name"; exit 2 ;; esac
done
state=$(readlink /overlay/.fs_state 2>/dev/null || cat /overlay/.fs_state 2>/dev/null || echo "?")
[ "$state" = 2 ] || { echo "  the settings storage is not ready (state $state): a change now would be lost; wait and run again"; end "REFUSED (storage not ready)" 1; }
[ -z "$(uci changes podkop 2>/dev/null)" ] || { echo "  Podkop has unsaved changes (from the browser?): revert them first (uci revert podkop)"; end "REFUSED (unsaved changes)" 1; }

set_exclusion() {   # NEWD: the black list file and its Podkop section, or both removed when empty
  if [ -n "$1" ]; then
    mkdir -p /etc/podkop
    tmpd="$DIRECT_FILE.new.$$"
    { for d in $1; do echo "$d"; done; } > "$tmpd" && mv -f "$tmpd" "$DIRECT_FILE" || { rm -f "$tmpd"; end "FAILED (black list file)" 1; }
    uci set "podkop.$DSEC=section"
    uci set "podkop.$DSEC.connection_type=exclusion"
    uci -q delete "podkop.$DSEC.local_domain_lists"
    uci add_list "podkop.$DSEC.local_domain_lists=$DIRECT_FILE"
  else
    uci -q delete "podkop.$DSEC"; rm -f "$DIRECT_FILE"
  fi
}
finish_commit() {   # commit, then restart unless the MODE switch pauses the VPN
  uci commit podkop || end "FAILED (uci commit)" 1
  sync
  if [ -f "$MARK" ]; then
    echo "  the VPN is paused by the MODE switch: Podkop not restarted; the new rules apply when it is resumed"
  else
    /etc/init.d/podkop restart >/dev/null 2>&1 || end "FAILED (Podkop did not restart)" 1
    echo "  Podkop restarted"
  fi
}

if [ "$action" = all ]; then
  lan_ip=$(uci -q get network.lan.ipaddr | sed 's|/.*||')
  lan_range=$(printf '%s' "$lan_ip" | sed -n 's/^\([0-9]*\.[0-9]*\.[0-9]*\)\.[0-9]*$/\1.0\/24/p')
  [ -n "$lan_range" ] || { echo "  no LAN address in network.lan.ipaddr"; end "FAILED (LAN range)" 1; }
  [ -n "$(uci -q get podkop.main.proxy_string)" ] || { echo "  main has no link (proxy_string)"; end "REFUSED (no link set)" 1; }
  newd=$(for d in $direct; do echo "$d"; done | sort -u)
  if [ "$(uci -q get podkop.main.fully_routed_ips)" = "$lan_range" ] && [ -z "$(uci -q get podkop.main.community_lists)$(uci -q get podkop.main.local_domain_lists)" ] \
     && [ "$(uci -q get "podkop.$DSEC.connection_type")" = exclusion ] && [ "$newd" = "$(sort -u "$DIRECT_FILE" 2>/dev/null)" ]; then show; end "UNCHANGED" 0; fi
  uci set podkop.main.connection_type=proxy
  uci set podkop.main.proxy_config_type=url
  uci -q delete podkop.main.community_lists
  uci -q delete podkop.main.local_domain_lists
  uci -q delete podkop.main.fully_routed_ips
  uci add_list "podkop.main.fully_routed_ips=$lan_range"
  uci -q delete podkop.settings.source_network_interfaces
  uci add_list podkop.settings.source_network_interfaces=br-lan
  set_exclusion "$newd"
  finish_commit
  show
  end "APPLIED (all through the VPN except $(printf '%s\n' "$newd" | grep -c .) suffixes)" 0
fi

new=$(for d in $domains; do echo "$d"; done | sort -u)
old=$( [ -f "$LIST_FILE" ] && sort -u "$LIST_FILE")
cur_comm=$(uci -q get podkop.main.community_lists | tr ' ' '\n' | sort -u | tr '\n' ' ')
want_comm=$(for c in $community; do echo "$c"; done | sort -u | tr '\n' ' ')
cur_files=$(uci -q get podkop.main.local_domain_lists)
newd=$(for d in $direct; do echo "$d"; done | sort -u)
oldd=$( [ -f "$DIRECT_FILE" ] && [ "$(uci -q get "podkop.$DSEC.connection_type")" = exclusion ] && sort -u "$DIRECT_FILE")
changed=""
[ "$new" = "$old" ] || changed="$changed list"
[ "$cur_comm" = "$want_comm" ] || changed="$changed community"
[ "$cur_files" = "$LIST_FILE" ] || changed="$changed list-file"
[ -z "$(uci -q get podkop.main.fully_routed_ips)" ] || changed="$changed everything->split"
[ "$newd" = "$oldd" ] || changed="$changed black-list"
if [ -z "$changed" ]; then show; end "UNCHANGED" 0; fi

echo "  changing:$changed"
mkdir -p /etc/podkop
tmpf="$LIST_FILE.new.$$"
{ for d in $new; do echo "$d"; done; } > "$tmpf" && mv -f "$tmpf" "$LIST_FILE" || { rm -f "$tmpf"; end "FAILED (list file)" 1; }   # v1.1: an empty list too
uci -q delete podkop.main.fully_routed_ips
uci -q delete podkop.main.community_lists
for c in $community; do uci add_list podkop.main.community_lists="$c"; done
uci -q delete podkop.main.local_domain_lists
uci add_list podkop.main.local_domain_lists="$LIST_FILE"
set_exclusion "$newd"
finish_commit
show
end "APPLIED ($(printf '%s\n' "$new" | grep -c .) domains, $(printf '%s\n' "$newd" | grep -c .) direct; community: ${community:-none})" 0
