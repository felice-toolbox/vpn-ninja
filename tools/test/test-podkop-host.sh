#!/usr/bin/env bash
# shellcheck disable=SC2015  # ok and bad never fail, so A && ok || bad is a plain if-else here
# Test for router/podkop-host.sh (POSIX sh) in an OpenWrt 25.12.6 container (real uci, real busybox sh). Podkop's
# command and service are stubs that record calls. /etc/config/podkop holds synthetic links only (documentation
# addresses, a fake ID): main.proxy_string on the old address, a URLTest list with one link on the old address and one
# on another, and a second section on another address; the main link's name also contains the old address (only the
# address after @ may change). Cases: --show prints scheme, address and port only (no ID, no
# key); --replace changes exactly the links on OLD (the camouflage name and parameters kept, the other links and the
# list order untouched), restarts Podkop once; the same --replace again is NOT FOUND (nothing written, no restart);
# paused by the MODE switch: written, not restarted; unsaved changes and storage not ready refused; bad addresses
# refused. Needs Docker and the image (pulled on first use).
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
img=openwrt/rootfs:aarch64_generic-25.12.6
cid=""
tmpd=$(mktemp -d) || exit 2; out="$tmpd/ph.out"; rcf="$tmpd/ph.rc"
cleanup() { [[ -n "$cid" ]] && docker rm -f "$cid" > /dev/null 2>&1; rm -rf -- "$tmpd"; true; }
trap cleanup EXIT
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
cid=$(docker run -d "$img" /bin/sh -c 'sleep 600')
ict() { docker exec "$cid" /bin/sh -c "$1"; }
docker cp "$root/router/podkop-host.sh" "$cid:/tmp/podkop-host.sh" > /dev/null
id="00000000-0000-4000-8000-$(printf %012d 1)"   # a fake client ID, built here: the commit check blocks any written-out UUID
l_main="vless://$id@203.0.113.7:443?security=reality&sni=camo.example&fp=firefox&pbk=PUBKEYAAA&flow=xtls-rprx-vision#B-443-was-203.0.113.7"
l_x="vless://$id@203.0.113.7:8443?security=reality&sni=camo.example&type=xhttp&pbk=PUBKEYAAA#B-8443"
l_other="trojan://secretpass@front.example:443?security=tls&type=ws&sni=front.example#other"   # by name: never chosen by itself
l_third="vless://$id@192.0.2.50:443?security=reality&sni=camo2.example&pbk=PUBKEYBBB#C"         # a second server address
ict "mkdir -p /overlay /etc/init.d && ln -sf 2 /overlay/.fs_state
printf '#!/bin/sh\necho podkop \"\$@\" >> /tmp/calls\n' > /usr/bin/podkop; chmod +x /usr/bin/podkop
printf '#!/bin/sh\necho init \"\$@\" >> /tmp/calls\n' > /etc/init.d/podkop; chmod +x /etc/init.d/podkop
cat > /etc/config/podkop <<'EOF'
config settings settings
	option dns_type udp
config section main
	option connection_type proxy
	option proxy_config_type url
	option proxy_string '$l_main'
	list urltest_proxy_links '$l_x'
	list urltest_proxy_links '$l_other'
config section second
	option connection_type proxy
	option proxy_string '$l_other'
EOF
: > /tmp/calls"
run() { local rc=0; ict "sh /tmp/podkop-host.sh $1" > "$out" 2>&1 || rc=$?; echo "$rc" > "$rcf"; }
st() { grep -q "^Status:     $1" "$out" && ok "$2" || bad "$2: $(grep Status "$out") rc $(cat "$rcf")"; }
restarts() { ict 'grep -c "init restart" /tmp/calls || true'; }
get() { ict "uci -q get podkop.$1"; }

run --show; st SHOWN "show: shown"
grep -q '^HOST main.proxy_string vless 203.0.113.7 443$' "$out" && grep -q '^HOST main.urltest_proxy_links trojan front.example 443$' "$out" \
  && ok "show: scheme, address, port per link" || bad "show: $(grep HOST "$out")"
! grep -q -E "$id|PUBKEY|secretpass" "$out" && ok "show: no ID, key or password printed" || bad "show: a secret printed"

run '--replace 198.51.100.9'; st "REPLACED (2 links" "replace NEW only: the one address in use found, REPLACED, 2 links"
[ "$(get main.proxy_string)" = "${l_main/@203.0.113.7:/@198.51.100.9:}" ] && ok "replace: main link has the new address, the rest kept" || bad "replace: main $(get main.proxy_string)"
[ "$(get main.urltest_proxy_links)" = "${l_x/203.0.113.7/198.51.100.9} $l_other" ] && ok "replace: list changed in place, order kept, other link untouched" || bad "replace: list $(get main.urltest_proxy_links)"
[ "$(get second.proxy_string)" = "$l_other" ] && ok "replace: other section untouched" || bad "replace: second $(get second.proxy_string)"
[ "$(restarts)" = 1 ] && ok "replace: Podkop restarted once" || bad "replace: restarts $(restarts)"
! grep -q -E "$id|PUBKEY|secretpass" "$out" && ok "replace: no secret printed" || bad "replace: a secret printed"

run '--replace 198.51.100.9'; st "UNCHANGED" "same replace again: UNCHANGED"
[ "$(cat "$rcf")" = 0 ] && [ "$(restarts)" = 1 ] && ok "unchanged: exit 0, no restart" || bad "unchanged: rc $(cat "$rcf"), restarts $(restarts)"
run '--replace 198.51.100.10 --from 203.0.113.99'; st "NOT FOUND" "--from an address not in use: NOT FOUND"
[ "$(cat "$rcf")" = 1 ] && [ "$(restarts)" = 1 ] && ok "not found: exit 1, no restart" || bad "not found: rc $(cat "$rcf"), restarts $(restarts)"

ict 'touch /etc/mode-switch.paused'
run '--replace 203.0.113.20'; st "REPLACED" "paused: REPLACED"
[ "$(restarts)" = 1 ] && grep -q 'not restarted' "$out" && ok "paused: written, not restarted" || bad "paused: restarts $(restarts)"
ict 'rm -f /etc/mode-switch.paused'

ict "uci set podkop.main.dns_type=doh"
run '--replace 198.51.100.9'; st "REFUSED (unsaved changes)" "unsaved changes: refused"
ict 'uci revert podkop'
ict 'ln -sf 1 /overlay/.fs_state'
run '--replace 198.51.100.9'; st "REFUSED (storage not ready)" "storage not ready: refused"
ict 'ln -sf 2 /overlay/.fs_state'

run "--replace 'bad;addr'"; [ "$(cat "$rcf")" = 2 ] && ok "bad NEW: exit 2" || bad "bad NEW: rc $(cat "$rcf")"
run '--replace'; [ "$(cat "$rcf")" = 2 ] && ok "missing NEW: exit 2" || bad "missing NEW: rc $(cat "$rcf")"
[ "$(get main.proxy_string)" = "${l_main/@203.0.113.7:/@203.0.113.20:}" ] && ok "refused runs changed nothing" || bad "refused runs: $(get main.proxy_string)"

ict "uci add_list podkop.main.urltest_proxy_links='$l_third' && uci commit podkop"
run '--replace 198.51.100.9'; st "REFUSED (2 addresses in use" "two server addresses: refused, asks for --from"
grep -q '203.0.113.20' "$out" && grep -q '192.0.2.50' "$out" && grep -q -- '--from' "$out" && ok "refusal names both addresses and --from" || bad "refusal: $(tail -n 6 "$out")"
run '--replace 198.51.100.9 --from 192.0.2.50'; st "REPLACED (1 links: 192.0.2.50 -> 198.51.100.9)" "--from picks one of two: REPLACED"
[ "$(get main.proxy_string)" = "${l_main/@203.0.113.7:/@203.0.113.20:}" ] && ok "--from: the other server untouched" || bad "--from: main $(get main.proxy_string)"

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
