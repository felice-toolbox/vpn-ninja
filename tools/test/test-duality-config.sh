#!/usr/bin/env bash
# v1.1: exercise Trojan over WebSocket as well as the original VLESS fixtures.
# Offline only. Usage: bash tools/test/test-duality-config.sh router.sh KIT_DIR [vless|trojan]
# Arguments are the reviewed public installer and the project APK kit directory.
# Never takes a subscription or a physical router address. No mounts or container networking.
#
# Cases: a plain two-profile install, the same Base64 feed, a failed refresh, a changed feed
# while paused, removal, and a profiles-only import on a fresh split-routing configuration.
# Check both a single URL and a URLTest group. A modified path must make the comparison fail.
# Compare Podkop's generated outbounds, check them with the kit engine, audit all other options,
# and prove that the original configuration can be restored. No service or VPN is started.
set -euo pipefail
[ "$#" -ge 2 ] && [ "$#" -le 3 ] || { echo "usage: bash $0 router.sh KIT_DIR [vless|trojan]" >&2; exit 2; }
protocol=${3:-vless}
case "$protocol" in vless|trojan) echo "Synthetic protocol: $protocol" ;; *) exit 2 ;; esac
installer=$1
kit=$2
digest=39133f9eaf96e2a2bab2149f4cc498e448aec747a77074cb122822362a21a121
image=openwrt/rootfs:aarch64_generic-25.12.6
[ "$(shasum -a 256 < "$installer" | awk '{print $1}')" = "$digest" ] ||
  { echo "Installer differs from reviewed v1.0.0. Review before testing." >&2; exit 2; }
pkgs=(podkop-0.7.24-r1.apk podkop-engine_1.14.6-r30_openwrt_aarch64_cortex-a53.apk
      jq-1.8.1-r2.apk coreutils-base64-9.9-r2.apk)
for name in "${pkgs[@]}"; do
  expected=$(awk -v f="$name" '$2 == f {print $1}' "$kit/SHA256SUMS")
  [ "$(shasum -a 256 < "$kit/$name" | awk '{print $1}')" = "$expected" ] ||
    { echo "Kit checksum mismatch for $name" >&2; exit 2; }
done
ids=()
cleanup() {
  for id in "${ids[@]+"${ids[@]}"}"; do docker rm -f "$id" >/dev/null 2>&1 || true; done
}
trap cleanup EXIT
trap 'exit 130' INT TERM

# The guest uses real UCI, Podkop's packaged defaults and its outbound generator. Extract
# the four APKs instead of installing router kernel modules into Docker's generic rootfs.
prepare_guest() {
  guest=$(docker run -d --pull=never --network none --security-opt no-new-privileges \
    --label vpn-ninja-test=1 "$image" /bin/sh -c 'sleep 600')
  ids+=("$guest")
  for name in "${pkgs[@]}"; do docker cp "$kit/$name" "$guest:/tmp/$name" >/dev/null; done
  docker exec "$guest" sh -c 'echo "$1" > /tmp/protocol' sh "$protocol"
  docker exec -i "$guest" /bin/sh -e <<'GUEST'
mkdir -p /tmp/pkg /etc/podkop /etc/crontabs /tmp/stubs
for file in /tmp/*.apk; do
  apk extract --allow-untrusted --destination /tmp/pkg "$file" >/dev/null
done
cp -R /tmp/pkg/usr/. /usr/
cp /tmp/pkg/etc/config/podkop /etc/config/podkop
ln -s /usr/libexec/base64-coreutils /tmp/stubs/base64
export PATH="/tmp/stubs:$PATH"
base64 --version | grep -q 'coreutils'
sing-box version | grep -q '1.14.6-pdk'
jq --version
# Fixture for a paused BERYL with existing rules, a dormant prior link and a work exclusion.
echo 'ifconfig.me' > /etc/podkop/vpn-domains.lst
echo 'original job' > /etc/crontabs/root
echo 'paused' > /etc/mode-switch.paused
uci batch <<'SETTINGS'
set podkop.main.proxy_string='old-profile'
delete podkop.main.community_lists
add_list podkop.main.community_lists='youtube'
add_list podkop.main.user_domains='site.invalid'
add_list podkop.main.user_subnets='192.0.2.0/24'
add_list podkop.main.local_domain_lists='/etc/podkop/vpn-domains.lst'
add_list podkop.settings.routing_excluded_ips='10.77.0.50'
set podkop.settings.dns_type='dot'
set podkop.settings.dns_server='77.88.8.8'
set podkop.settings.bootstrap_dns_server='77.88.8.8'
commit podkop
SETTINGS
cp /etc/config/podkop /tmp/baseline
uci show podkop | sort > /tmp/before

# Source only the functions above Podkop's command dispatcher. Run the same generator
# on each guest, without invoking its firewall, system DNS or daemon startup.
sed '/^case "\$1" in/,$d' /usr/bin/podkop > /tmp/functions
cat > /tmp/generate <<'GENERATE'
. /tmp/functions
log() { :; }
config='{"outbounds":[]}'
sing_box_configure_outbounds
printf '%s\n' "$config" | jq -S . > /tmp/out.json
GENERATE
cat > /tmp/check <<'CHECK'
set -e
ash /tmp/generate
jq --arg protocol "$(cat /tmp/protocol)" -e '
  [.outbounds[] | select(.type==$protocol)] as $members |
  [.outbounds[] | select(.type=="urltest")] as $groups |
  [.outbounds[] | select(.type=="selector")] as $selectors |
  ($members | length) == 2 and ($groups | length) == 1 and ($selectors | length) == 1 and
  ($members | map(.transport.type)) == (if $protocol=="trojan" then ["ws","ws"] else ["ws","xhttp"] end) and
  ($members | all(.tls.enabled)) and
  (if $protocol=="trojan" then ($members | map(.password)) == ["test-1","test-2"] else true end) and
  ($members | map(.server)) == ["192.0.2.1","192.0.2.2"] and
  $groups[0].outbounds == ($members | map(.tag)) and $selectors[0].default == $groups[0].tag
' /tmp/out.json >/dev/null
sing-box check -c /tmp/out.json
CHECK
GUEST
}

prepare_guest
vendor=$guest
docker cp "$installer" "$vendor:/tmp/vendor.sh" >/dev/null
docker exec -i "$vendor" /bin/sh -e -s -- "$digest" <<'VENDOR'
echo "$1  /tmp/vendor.sh" | sha256sum -c -
# Stub just the Podkop package query, WAN fetch, LAN discovery, system logger and services.
# Any attempt at a package installation or an unexpected request fails.
cat > /tmp/stubs/apk <<'APK'
#!/bin/sh
[ "$*" = "info -e podkop" ] && [ -x /usr/bin/podkop ] || { touch /tmp/unexpected-apk; exit 1; }
APK
cat > /tmp/stubs/wget <<'WGET'
#!/bin/sh
[ "$#" = 4 ] && [ "$1" = -qO- ] && [ "$2" = -U ] &&
  [ "$3" = 'duality-router/1.0.0 (OpenWrt)' ] &&
  [ "$4" = 'https://fixture.invalid/v1/sub/test?format=links' ] || exit 2
cat /tmp/response
WGET
printf '#!/bin/sh\necho "1: br-lan inet 10.77.0.1/24"\n' > /tmp/stubs/ip
printf '#!/bin/sh\necho "NETWORK=10.77.0.0 PREFIX=24"\n' > /tmp/stubs/ipcalc.sh
printf '#!/bin/sh\nexit 0\n' > /tmp/stubs/logger
for name in cron podkop; do
  printf '#!/bin/sh\necho "%s $*" >> /tmp/service-events\n' "$name" > "/etc/init.d/$name"
  chmod +x "/etc/init.d/$name"
done
chmod +x /tmp/stubs/*
export PATH="/tmp/stubs:$PATH"
# Deterministic dummy IDs and documentation-only hosts. Query strings and fragments must survive.
for n in 1 2; do
  if [ "$(cat /tmp/protocol)" = trojan ]; then
    printf 'trojan://test-%s@192.0.2.%s:443?security=tls&sni=example.invalid&type=ws&host=example.invalid&path=%%2Ftest#test-%s\n' "$n" "$n" "$n"
    continue
  fi
  uuid=$(printf '%08d-%04d-%04d-%04d-%012d' "$n" 0 4000 8000 "$n")
  if [ "$n" = 1 ]; then transport=ws; else transport=xhttp; fi
  printf 'vless://%s@192.0.2.%s:443?encryption=none&security=tls&sni=example.invalid&type=%s&host=example.invalid&path=%%2Ftest#test-%s\n' \
    "$uuid" "$n" "$transport" "$n"
done > /tmp/expected
sed 's/$/\r/' /tmp/expected > /tmp/response
sh /tmp/vendor.sh install 'https://fixture.invalid/v1/sub/test?old=1' >/dev/null
[ ! -e /tmp/unexpected-apk ]
[ "$(uci get podkop.main.connection_type)" = proxy ]
[ "$(uci get podkop.main.proxy_config_type)" = urltest ]
# Only the profile list crosses to the other guest. No code or other configuration is exported.
(
  set +e
  . /lib/functions.sh
  config_load podkop || exit 1
  output_link() { printf '%s\n' "$1"; }
  config_list_foreach main urltest_proxy_links output_link
) > /tmp/profiles
cmp /tmp/expected /tmp/profiles
echo "PASS  plain feed matched both UCI entries byte for byte after CRLF normalization"
[ "$(uci get podkop.main.fully_routed_ips)" = 10.77.0.0/24 ]
for field in community_lists user_domains user_subnets; do
  if uci -q get "podkop.main.$field" >/dev/null; then exit 1; fi
done
[ "$(uci get podkop.main.local_domain_lists)" = /etc/podkop/vpn-domains.lst ]
[ "$(uci get podkop.settings.routing_excluded_ips)" = 10.77.0.50 ]
[ "$(uci get podkop.settings.dns_type)" = doh ]
[ "$(uci get podkop.settings.dns_server)" = 1.1.1.1 ]
[ "$(uci get podkop.settings.bootstrap_dns_server)" = 1.1.1.1 ]
[ -s /etc/duality-router/subscription ] && [ -x /usr/bin/duality-router ] || exit 1
grep -qF '17 */6 * * * /usr/bin/duality-router update' /etc/crontabs/root
grep -qx 'podkop restart' /tmp/service-events
echo "PASS  vendor changed routing and DNS, added helper, subscription and six-hour job"
sh /tmp/check
cp /tmp/out.json /tmp/group.json
echo "PASS  Podkop generated the expected TLS URLTest group and the kit engine accepted it"

: > /tmp/service-events
cp /etc/config/podkop /tmp/installed
base64 /tmp/expected > /tmp/response
duality-router update
cmp /tmp/installed /etc/config/podkop
[ ! -s /tmp/service-events ]
: > /tmp/response
if duality-router update >/dev/null 2>&1; then exit 1; fi
cmp /tmp/installed /etc/config/podkop
[ ! -s /tmp/service-events ]
echo "PASS  unchanged Base64 and empty refresh kept the current group without restart"
head -n 1 /tmp/expected | base64 > /tmp/response
duality-router update
[ "$(uci get podkop.main.urltest_proxy_links)" = "$(head -n 1 /tmp/expected)" ]
[ -f /etc/mode-switch.paused ]
grep -qx 'podkop enable' /tmp/service-events
grep -qx 'podkop restart' /tmp/service-events
echo "PASS  changed Base64 feed requested enable and restart even while paused"
duality-router remove
[ "$(uci get podkop.settings.dns_type)" = doh ]
[ "$(uci get podkop.main.proxy_config_type)" = urltest ]
[ ! -e /etc/duality-router/subscription ]
[ "$(cat /etc/crontabs/root)" = 'original job' ]
grep -qx 'podkop disable' /tmp/service-events
echo "PASS  remove left changed settings and requested disable"
VENDOR

prepare_guest
clean=$guest
docker exec "$vendor" cat /tmp/profiles | docker exec -i "$clean" sh -c 'cat > /tmp/profiles'
docker exec -i "$clean" /bin/sh -e <<'CLEAN'
[ "$(uci get podkop.main.connection_type)" = proxy ]
[ "$(uci get podkop.main.proxy_config_type)" = url ]
# First prove the smallest possible change from the project's single URL baseline.
uci set podkop.main.proxy_string="$(head -n 1 /tmp/profiles)"
uci commit podkop
ash /tmp/generate
sing-box check -c /tmp/out.json
jq --arg protocol "$(cat /tmp/protocol)" -e '[.outbounds[] | select(.type==$protocol)] | length == 1 and .[0].transport.type == "ws"' /tmp/out.json >/dev/null
grep -v '^podkop\.main\.proxy_string=' /tmp/before > /tmp/kept
uci show podkop | sort | grep -v '^podkop\.main\.proxy_string=' > /tmp/after
cmp /tmp/kept /tmp/after
cp /tmp/out.json /tmp/single.json
echo "PASS  one server needed only proxy_string in existing proxy / url mode"

cp /tmp/baseline /etc/config/podkop
uci set podkop.main.proxy_config_type=urltest
while IFS= read -r link; do uci add_list podkop.main.urltest_proxy_links="$link"; done < /tmp/profiles
uci commit podkop
sh /tmp/check
unchanged() { grep -vE '^podkop\.main\.(proxy_config_type|urltest_proxy_links)='; }
unchanged < /tmp/before > /tmp/kept
uci show podkop | sort | unchanged > /tmp/after
cmp /tmp/kept /tmp/after
[ "$(cat /etc/podkop/vpn-domains.lst)" = 'ifconfig.me' ]
[ "$(cat /etc/crontabs/root)" = 'original job' ]
[ "$(cat /etc/mode-switch.paused)" = paused ]
[ ! -e /usr/bin/duality-router ]
[ ! -e /etc/duality-router ]
echo "PASS  clean guest changed only proxy_config_type and urltest_proxy_links"
cp /tmp/out.json /tmp/group.json
jq --arg protocol "$(cat /tmp/protocol)" -S '.outbounds[] | select(.type==$protocol) | del(.tag)' /tmp/single.json > /tmp/single-member
jq --arg protocol "$(cat /tmp/protocol)" -S '[.outbounds[] | select(.type==$protocol)][0] | del(.tag)' /tmp/group.json > /tmp/group-member
cmp /tmp/single-member /tmp/group-member
echo "PASS  single outbound matched the first member apart from its tag"

# A negative control. Change only a transport path, keeping credentials and servers.
sed -i 's/path=%2Ftest#/path=%2Fchanged#/' /etc/config/podkop
sh /tmp/check
if cmp -s /tmp/group.json /tmp/out.json; then echo "FAIL  path mutation went undetected"; exit 1; fi
echo "PASS  changing the transport path changed the outbound despite identical credentials"
cp /tmp/baseline /etc/config/podkop
uci show podkop | sort > /tmp/restored
cmp /tmp/before /tmp/restored
echo "PASS  original Podkop configuration restored"
CLEAN
# Compare canonical JSON, including every transport setting and credential, without printing it.
outbound_hash() { docker exec "$1" sha256sum /tmp/group.json | awk '{print $1}'; }
expected_hash=$(outbound_hash "$vendor")
actual_hash=$(outbound_hash "$clean")
[ -n "$expected_hash" ] && [ "$actual_hash" = "$expected_hash" ] ||
  { echo "FAIL  vendor and profiles-only outbounds differ"; exit 1; }
echo "PASS  identical outbound JSON, including URLTest membership and automatic selection"
echo "ALL PASS (offline fixtures only)"
