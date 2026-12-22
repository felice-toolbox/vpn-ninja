#!/usr/bin/env bash
# shellcheck disable=SC2154  # parameters are set by p_def/p_complete (lib/params.sh)
# camouflage-candidates.sh v1.0 - read-only: which of the given sites suit a Reality server as its camouflage site,
# ranked, without scanning anyone (first use: server D on AWS, where a neighbour scan is against AWS's acceptable-use
# policy, D-35; no own domain, D-34).
#
# Per site: (1) does it answer TLS 1.3 with HTTP/2 (ALPN h2), the test server/setup-server.sh applies, here from this
# computer, 8 s; (2) its IPv4 addresses; (3) whether they lie in AWS's published address ranges, and which service
# and region (ip-ranges.json, downloaded once, or --ranges FILE). Ranked: TLS 1.3+h2 and hosted in the --region first,
# then other AWS regions, then AWS-global (CloudFront), then not on AWS; a site without TLS 1.3+h2 is unusable.
# The final word is the server's own: setup-server.sh --camouflage checks the pick from the server, and
# server/reality-check.sh proves the relay afterwards. Through a VPN app the TLS answer is still real data (a
# handshake), but run it without one when you can.
# The sites go in on the command line: no site list is kept in the repository (privacy rule: the chosen camouflage
# site is never committed).
# Writes <log-dir>/EVIDENCE-camouflage-candidates-<time>.txt.
#
# Usage:  bash mac/camouflage-candidates.sh --sites "a.example b.example" | --sites-file FILE [--region eu-north-1] \
#           [--ranges FILE] --log-dir DIR   (a file keeps domain names out of pasted commands: LESSONS L18)
# Time: about 10 s per site that does not answer, under 1 s per one that does.
# Exit: 0 at least one usable site, 1 none, 2 wrong usage, 3 AWS's ranges could not be read.
# Tested by tools/test/test-camouflage-candidates.sh (stub openssl, a fake ranges file, VPN_TEST_RESOLVE).
set -u
root=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=mac/lib-field.sh
. "$root/mac/lib-field.sh"
p_def sites   --sites   opt text   -          "the candidate sites (host names), space-separated"
p_def sfile   --sites-file opt file -         "or a file of candidate sites, one per line (# comments allowed)"
p_def region  --region  opt text   eu-north-1 "the server's AWS region (ranked first)"
p_def ranges  --ranges  opt text   -          "AWS's ip-ranges.json (none: downloaded from AWS)"
p_def out_dir --log-dir req logdir -          "folder for the log"
p_parse "$@"
P_SUMMARY_QUIET=1
p_complete
[ -z "$sfile" ] || sites="$sites $(sed -e 's/#.*//' "$sfile" | tr -s '[:space:]' ' ')"
[ -n "${sites// /}" ] || { echo "error: give --sites or --sites-file" >&2; exit 2; }
for s in $sites; do [[ "$s" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]] || { echo "error: '$s' is not a host name" >&2; exit 2; }; done
[[ "$region" =~ ^[a-z]{2}-[a-z]+-[0-9]$ ]] || { echo "error: --region '$region' is not an AWS region" >&2; exit 2; }
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
log="$out_dir/EVIDENCE-camouflage-candidates-$(date -u +%Y%m%d-%H%M%S).txt"
f_begin camouflage-candidates.sh 1.0 "$log" "region: $region"
sec() { printf '\n---- %s ----\n' "$1"; }

sec "AWS's address ranges"
if [ -z "$ranges" ]; then
  ranges="$tmp/ip-ranges.json"
  curl -fsS --max-time 20 -o "$ranges" "https://ip-ranges.amazonaws.com/ip-ranges.json" 2>&1 || { echo "  could not download AWS's ranges"; f_end "NO RANGES" 3; }
fi
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print("  published", d.get("createDate","?"), "-", len(d["prefixes"]), "IPv4 ranges")' "$ranges" 2>&1 \
  || { echo "  not a readable ip-ranges.json: $ranges"; f_end "NO RANGES" 3; }

sec "TLS 1.3 with HTTP/2, from this computer"
tls() {   # SITE -> "yes" when it answers TLS 1.3 with ALPN h2 within 8 s (the check setup-server.sh applies)
  local out
  out=$(echo | perl -e 'alarm 8; exec @ARGV' openssl s_client -connect "$1:443" -servername "$1" -tls1_3 -alpn h2 2>/dev/null) || true   # no answer: "no"
  if printf '%s' "$out" | grep -q "ALPN protocol: h2" && printf '%s' "$out" | grep -q "TLSv1.3"; then echo yes; else echo no; fi
}
: > "$tmp/tls"
for s in $sites; do r=$(tls "$s"); echo "$s $r" >> "$tmp/tls"; echo "  $s: $r"; done

sec "Hosting and rank (region $region first)"
python3 -I - "$ranges" "$region" "$tmp/tls" "${VPN_TEST_RESOLVE:-}" <<'PY'
import ipaddress, json, socket, sys
ranges, region, tlsf, fake = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
pre = [(ipaddress.ip_network(p["ip_prefix"]), p["region"], p["service"]) for p in json.load(open(ranges))["prefixes"]]
fixed = {}
if fake:   # tests: "site address..." lines instead of DNS
    for line in open(fake):
        w = line.split()
        if w: fixed[w[0]] = w[1:]
def addrs(site):
    if site in fixed: return fixed[site]
    try: return sorted({a[4][0] for a in socket.getaddrinfo(site, 443, socket.AF_INET, socket.SOCK_STREAM)})
    except OSError: return []
def where(ip):
    a = ipaddress.ip_address(ip); hits = [(r, s) for n, r, s in pre if a in n]
    if not hits: return None
    regs = {r for r, _ in hits}; svcs = sorted({s for _, s in hits} - {"AMAZON"}) or ["AMAZON"]
    reg = region if region in regs else sorted(regs - {"GLOBAL"} or regs)[0]
    return reg, "/".join(svcs)
rows = []
for line in open(tlsf):
    site, ok = line.split()
    ips = addrs(site); hosts = [w for w in (where(i) for i in ips) if w]
    if ok != "yes": rank, note = 9, "unusable: no TLS 1.3 with HTTP/2"
    elif not ips: rank, note = 9, "unusable: no IPv4 address"
    elif any(h[0] == region for h in hosts): rank, note = 1, f"AWS {region} ({hosts[0][1]})"
    elif any(h[0] not in ("GLOBAL",) for h in hosts): rank, note = 2, f"AWS, another region ({hosts[0][0]}, {hosts[0][1]})"
    elif hosts: rank, note = 3, f"AWS global ({hosts[0][1]})"
    else: rank, note = 4, "not on AWS"
    rows.append((rank, site, note, " ".join(ips[:3])))
for rank, site, note, ips in sorted(rows):
    print(f"  {rank}  {site:32} {note:44} {ips}")
usable = [r for r in rows if r[0] < 9]
print()
print("  BEST: " + (sorted(usable)[0][1] if usable else "none"))
sys.exit(0 if usable else 1)
PY
rc=$?
echo "  (1 = same AWS region, 2 = another AWS region, 3 = AWS global, 4 = not on AWS, 9 = unusable)"
echo "  Next: setup-server.sh --camouflage <BEST> on the server, then server/reality-check.sh"
if [ "$rc" -eq 0 ]; then f_end "RANKED" 0; else f_end "NO USABLE SITE" 1; fi
