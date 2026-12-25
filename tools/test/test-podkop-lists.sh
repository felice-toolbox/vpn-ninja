#!/usr/bin/env bash
# Test for router/podkop-lists.sh (POSIX sh) in an OpenWrt 25.12.6 container (real uci, real busybox sh). Podkop's
# command and service are stubs that record calls; /etc/config/podkop starts as Podkop 0.7.24's shipped default plus
# "everything through the VPN" (fully_routed_ips), as router/podkop-set.sh v1.0 left it. Cases: --show of the full
# tunnel; --apply switches to split with exactly the given domains and youtube, restarts Podkop once; the same --apply
# again is UNCHANGED (no restart); a changed list restarts again; paused by the MODE switch: written, not restarted;
# storage not ready and unsaved changes refused; a bad domain refused. Needs Docker and the image (no download if cached).
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
img=openwrt/rootfs:aarch64_generic-25.12.6
cid=""
tmpd=$(mktemp -d) || exit 2; out="$tmpd/pl.out"; rcf="$tmpd/pl.rc"
cleanup() { [[ -n "$cid" ]] && docker rm -f "$cid" > /dev/null 2>&1; rm -rf -- "$tmpd"; true; }
trap cleanup EXIT
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
cid=$(docker run -d "$img" /bin/sh -c 'sleep 600')
ict() { docker exec "$cid" /bin/sh -c "$1"; }
docker cp "$root/router/podkop-lists.sh" "$cid:/tmp/podkop-lists.sh" > /dev/null
ict 'mkdir -p /overlay /etc/init.d && ln -sf 2 /overlay/.fs_state
printf "#!/bin/sh\necho podkop \"\$@\" >> /tmp/calls\n" > /usr/bin/podkop; chmod +x /usr/bin/podkop
printf "#!/bin/sh\necho init \"\$@\" >> /tmp/calls\n" > /etc/init.d/podkop; chmod +x /etc/init.d/podkop
cat > /etc/config/podkop <<EOF
config settings settings
	option dns_type udp
config section main
	option connection_type proxy
	option proxy_config_type url
	list fully_routed_ips 192.168.1.0/24
EOF
: > /tmp/calls'
run() { local rc=0; ict "sh /tmp/podkop-lists.sh $1" > "$out" 2>&1 || rc=$?; echo "$rc" > "$rcf"; }
st() { grep -q "^Status:     $1" "$out" && ok "$2" || bad "$2: $(grep Status "$out") rc $(cat "$rcf")"; }
restarts() { ict 'grep -c "init restart" /tmp/calls || true'; }

run --show; st SHOWN "show: shown"
grep -q '^MODE everything' "$out" && grep -q '^PAUSED no' "$out" && ok "show: everything, not paused" || bad "show: $(head -n 8 "$out")"

run '--apply --domains "b.example a.example" --community youtube'; st "APPLIED (2 domains" "apply: APPLIED with 2 domains"
[ "$(ict 'cat /etc/podkop/vpn-domains.lst' | tr '\n' ' ')" = "a.example b.example " ] && ok "apply: list file sorted, one per line" || bad "apply: list $(ict 'cat /etc/podkop/vpn-domains.lst')"
[ -z "$(ict 'uci -q get podkop.main.fully_routed_ips')" ] && ok "apply: everything -> split" || bad "apply: fully_routed_ips left"
[ "$(ict 'uci -q get podkop.main.community_lists')" = youtube ] && [ "$(ict 'uci -q get podkop.main.local_domain_lists')" = /etc/podkop/vpn-domains.lst ] && ok "apply: youtube and our list file set" || bad "apply: uci $(ict 'uci show podkop.main')"
[ "$(restarts)" = 1 ] && ok "apply: Podkop restarted once" || bad "apply: restarts $(restarts)"
grep -q '^LIST a.example' "$out" && grep -q '^MODE split' "$out" && ok "apply: ends by showing the new state" || bad "apply: no show"

run '--apply --domains "a.example b.example"'; st UNCHANGED "same apply: UNCHANGED"
[ "$(restarts)" = 1 ] && ok "same apply: no restart" || bad "same apply: restarts $(restarts)"
run '--apply --domains "a.example c.example"'; st "APPLIED" "changed list: APPLIED"
[ "$(restarts)" = 2 ] && ok "changed list: restarted" || bad "changed list: restarts $(restarts)"

ict 'date > /etc/mode-switch.paused'
run '--apply --domains "d.example"'; st "APPLIED" "paused: APPLIED"
[ "$(restarts)" = 2 ] && grep -q "paused by the MODE switch" "$out" && ok "paused: written, not restarted" || bad "paused: restarts $(restarts)"
run --show; grep -q '^PAUSED yes' "$out" && ok "show: paused" || bad "show paused"
ict 'rm -f /etc/mode-switch.paused'
run '--apply --domains ""'; st "APPLIED (0 domains" "an empty list: APPLIED with 0 domains (review 3)"
[ ! -s "$(ict 'cat /etc/podkop/vpn-domains.lst' > /dev/null; echo)" ] && [ -z "$(ict 'cat /etc/podkop/vpn-domains.lst')" ] && ok "an empty list: the file is empty" || bad "empty list file: $(ict 'cat /etc/podkop/vpn-domains.lst')"

ict 'ln -sf 1 /overlay/.fs_state'
run '--apply --domains "e.example"'; st "REFUSED (storage not ready)" "storage not ready: refused"
ict 'ln -sf 2 /overlay/.fs_state; uci set podkop.main.proxy_string=x'
run '--apply --domains "e.example"'; st "REFUSED (unsaved changes)" "unsaved changes: refused"
ict 'uci revert podkop'
run '--apply --domains "aws a2z.com"'; st "APPLIED (2 domains" "a one-label suffix (aws) accepted"
# v1.2: a black list: vk.com direct although com is on the VPN list (Podkop's exclusion section)
run '--apply --domains "com ai" --direct-domains "vk.com"'; st "APPLIED (2 domains, 1 direct" "black list: applied"
[ "$(ict 'uci -q get podkop.vpnn_direct.connection_type')" = exclusion ] && [ "$(ict 'uci -q get podkop.vpnn_direct.local_domain_lists')" = /etc/podkop/direct-domains.lst ] \
  && [ "$(ict 'cat /etc/podkop/direct-domains.lst')" = vk.com ] && ok "black list: an exclusion section with its file" || bad "black list: $(ict 'uci show podkop.vpnn_direct')"
grep -q '^DIRECT vk.com' "$out" && grep -q '^LIST com' "$out" && ok "black list: shown as DIRECT, white as LIST" || bad "black list: show"
run '--apply --domains "com ai" --direct-domains "vk.com"'; st "UNCHANGED" "black list: the same again is UNCHANGED"
run '--apply --domains "com ai"'; st "APPLIED (2 domains, 0 direct" "black list emptied: applied"
[ -z "$(ict 'uci -q get podkop.vpnn_direct || true')" ] && ! ict 'test -e /etc/podkop/direct-domains.lst' && ok "black list emptied: section and file removed" || bad "black list not removed"
# v1.3: all-except: the whole LAN into the VPN but the given suffixes, which go direct (D-38)
ict "uci set network.lan.ipaddr='10.77.0.1/24' 2>/dev/null || { touch /etc/config/network; uci set network.lan=interface; uci set network.lan.ipaddr='10.77.0.1/24'; }; uci commit network
uci add_list podkop.settings.routing_excluded_ips=10.77.0.50; uci set podkop.main.proxy_string=vless-kept; uci add_list podkop.main.user_domains=left.example; uci commit podkop"
run '--all-except "ru"'; st "APPLIED (all through the VPN except 1 suffixes)" "all-except: applied"
[ "$(ict 'uci -q get podkop.main.fully_routed_ips')" = 10.77.0.0/24 ] && ok "all-except: the LAN range is fully routed" || bad "all-except: range $(ict 'uci -q get podkop.main.fully_routed_ips')"
[ -z "$(ict 'uci -q get podkop.main.community_lists || true')" ] && [ -z "$(ict 'uci -q get podkop.main.local_domain_lists || true')" ] && ok "all-except: no VPN lists left" || bad "all-except: VPN lists left"
[ "$(ict 'uci -q get podkop.vpnn_direct.connection_type')" = exclusion ] && [ "$(ict 'cat /etc/podkop/direct-domains.lst')" = ru ] && ok "all-except: ru in the exclusion section" || bad "all-except: exclusion $(ict 'uci show podkop.vpnn_direct')"
[ "$(ict 'uci -q get podkop.main.proxy_string')" = vless-kept ] && [ "$(ict 'uci -q get podkop.settings.routing_excluded_ips')" = 10.77.0.50 ] && ok "all-except: the link and excluded devices kept" || bad "all-except: link or exclusions changed"
[ "$(ict 'uci -q get podkop.settings.source_network_interfaces')" = br-lan ] && ok "all-except: source br-lan" || bad "all-except: interfaces"
grep -q '^MODE everything' "$out" && grep -q '^DIRECT ru' "$out" && ok "all-except: shown" || bad "all-except: show"
run '--all-except "ru"'; st UNCHANGED "all-except again: UNCHANGED"
ict 'date > /etc/mode-switch.paused'; n=$(restarts)
run '--all-except "ru su"'; st "APPLIED" "all-except while paused: applied"
[ "$(restarts)" = "$n" ] && ok "all-except while paused: not restarted" || bad "paused restarts $(restarts)"
ict 'rm -f /etc/mode-switch.paused'
run '--apply --domains "com"'; st "APPLIED" "back to split routing"
[ -z "$(ict 'uci -q get podkop.main.fully_routed_ips || true')" ] && ok "back to split: fully routed removed" || bad "back to split"
run '--all-except ""'; [ "$(cat "$rcf")" = 2 ] && ok "all-except without a suffix: exit 2" || bad "empty: rc $(cat "$rcf")"
run '--all-except "Bad_Domain"'; [ "$(cat "$rcf")" = 2 ] && ok "all-except with a bad suffix: exit 2" || bad "bad suffix: rc $(cat "$rcf")"
run '--apply --domains "a..b"'; [ "$(cat "$rcf")" = 2 ] && ok "a malformed domain (a..b): exit 2" || bad "a..b: rc $(cat "$rcf")"
run '--apply --domains "Bad_Domain"'; [ "$(cat "$rcf")" = 2 ] && ok "bad domain: exit 2" || bad "bad domain: rc $(cat "$rcf")"
run '--frobnicate'; [ "$(cat "$rcf")" = 2 ] && ok "unknown option: exit 2" || bad "unknown option"
echo; [ "$fails" -eq 0 ] && echo "ALL PASS" || { echo "$fails FAILED"; exit 1; }
