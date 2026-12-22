#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015,SC2034,SC2012  # check expressions are evaluated later by check() (they read logf); ok/bad
# never fail; ls -t picks the newest of the tool's own log names
# Test for mac/camouflage-candidates.sh: a fake openssl on PATH (TLS 1.3 + h2 only for the sites in STUB_TLS_OK, every
# call recorded), a fake ip-ranges.json with documentation addresses, and name lookups from VPN_TEST_RESOLVE; no
# network, writes only under a temporary directory. Cases: five sites ranked (same region, other region, AWS global,
# not AWS, no TLS 1.3) with the best named; the TLS test is the one setup-server.sh applies (-tls1_3 -alpn h2, SNI);
# no usable site: exit 1; an unreadable ranges file: exit 3; a bad host name or region: exit 2.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
mkdir -p "$tmp/bin"
cat > "$tmp/bin/openssl" <<EOF
#!/usr/bin/env bash
echo "openssl \$*" >> "$tmp/calls"
sni=""; prev=""; for a in "\$@"; do [ "\$prev" = -servername ] && sni="\$a"; prev="\$a"; done
case " \${STUB_TLS_OK:-} " in *" \$sni "*) printf 'Protocol: TLSv1.3\nALPN protocol: h2\n' ;; *) echo "handshake failure" >&2; exit 1 ;; esac
EOF
chmod +x "$tmp/bin/openssl"
cat > "$tmp/ranges.json" <<'EOF'
{"createDate": "2026-12-20-00-00-00", "prefixes": [
 {"ip_prefix": "192.0.2.0/25", "region": "eu-north-1", "service": "AMAZON"},
 {"ip_prefix": "192.0.2.0/25", "region": "eu-north-1", "service": "EC2"},
 {"ip_prefix": "192.0.2.128/25", "region": "eu-central-1", "service": "EC2"},
 {"ip_prefix": "198.51.100.0/24", "region": "GLOBAL", "service": "CLOUDFRONT"}]}
EOF
printf '%s\n' "same.example 192.0.2.10" "other.example 192.0.2.200" "edge.example 198.51.100.7" "plain.example 203.0.113.5" "old.example 192.0.2.11" > "$tmp/resolve"
run() {   # EXPECTED-EXIT ARGS...: sets rc, out, logf
  local want="$1"; shift; rc=0; : > "$tmp/calls"
  PATH="$tmp/bin:$PATH" VPN_TEST_RESOLVE="$tmp/resolve" P_NONINTERACTIVE=1 bash "$root/mac/camouflage-candidates.sh" \
    --ranges "$tmp/ranges.json" --log-dir "$tmp/out" "$@" > "$tmp/stdout" 2>&1 < /dev/null || rc=$?
  out="$tmp/stdout"; logf=$(ls -t "$tmp"/out/EVIDENCE-camouflage-candidates-* 2>/dev/null | head -n 1 || true)
  [ "$rc" -eq "$want" ] || echo "     (exit $rc, wanted $want: $(tail -n 3 "$out" | tr '\n' ' '))"
}

export STUB_TLS_OK="same.example other.example edge.example plain.example"
run 0 --sites "plain.example old.example edge.example other.example same.example"
check "ranked: RANKED, exit 0, the same-region site best" '[ "$rc" = 0 ] && grep -q "^Status:     RANKED" "$logf" && grep -q "BEST: same.example" "$logf"'
check "ranks 1 same region, 2 other region, 3 AWS global, 4 not AWS, 9 no TLS 1.3" 'grep -q -E "^  1  same.example +AWS eu-north-1 \(EC2\)" "$logf" && grep -q -E "^  2  other.example +AWS, another region \(eu-central-1, EC2\)" "$logf" && grep -q -E "^  3  edge.example +AWS global \(CLOUDFRONT\)" "$logf" && grep -q -E "^  4  plain.example +not on AWS" "$logf" && grep -q -E "^  9  old.example +unusable: no TLS 1.3" "$logf"'
check "sorted best first" '[ "$(grep -E "^  [0-9]  " "$logf" | head -n 1 | awk "{print \$2}")" = same.example ]'
check "the TLS test is the one setup-server.sh applies: TLS 1.3, ALPN h2, SNI per site" '[ "$(grep -c -- "-tls1_3 -alpn h2" "$tmp/calls")" = 5 ] && grep -q -- "-connect other.example:443 -servername other.example" "$tmp/calls"'
check "the ranges file is described" 'grep -q "published 2026-12-20-00-00-00 - 4 IPv4 ranges" "$logf"'

export STUB_TLS_OK=""
run 1 --sites "same.example plain.example"; check "no usable site: NO USABLE SITE, exit 1" '[ "$rc" = 1 ] && grep -q "^Status:     NO USABLE SITE" "$logf" && grep -q "BEST: none" "$logf"'
echo "not json" > "$tmp/bad.json"
run 3 --sites "same.example" --ranges "$tmp/bad.json"; check "an unreadable ranges file: exit 3" '[ "$rc" = 3 ] && grep -q "NO RANGES" "$logf"'
printf '%s\n' "# candidates" "same.example   # a comment" "" "plain.example" > "$tmp/sites.txt"
export STUB_TLS_OK="same.example plain.example"
run 0 --sites-file "$tmp/sites.txt"; check "a sites file (comments, blank lines) is read" '[ "$rc" = 0 ] && grep -q "BEST: same.example" "$logf" && [ "$(grep -c -- "-servername" "$tmp/calls")" = 2 ]'
run 2 --log-dir "$tmp/out"; check "neither --sites nor --sites-file: exit 2" '[ "$rc" = 2 ]'
run 2 --sites "bad_name;rm"; check "a bad host name: exit 2" '[ "$rc" = 2 ]'
run 2 --sites "same.example" --region "nowhere"; check "a bad region: exit 2" '[ "$rc" = 2 ]'

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
