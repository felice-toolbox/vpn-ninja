# STATUS (updated 2026-12-16)

**Next session’s first task** — [Set up Duality on BERYL-150F](src/pages/duality-beryl.html#session) using the existing
OpenWrt and Podkop installation. [Queue item 1](NEXT-STEPS.md) covers the missing private transfer step.
The VM checks are complete. The router trial is pending. Keep BERYL-7C95 frozen.

Terms: [glossary](GLOSSARY.md).

**Server C: parked (user, 2026-12-25).** The server was terminated (the user's statement) and the user is discussing it with the hoster's support. No work, check or renewal until support answers. It stays excluded (D-33). `mac/block-scope.sh` on 2026-12-25 from the home line: ADDRESS ONLY.

**BERYL-150F (2026-12-25): everything through the VPN except `.ru`, `.рф`, `.рус` (D-38), working.** Podkop check 20 of 20 with the VPN on; paused gives plain internet. ChatGPT's trace shows the VPN exit (user's report). Cause of an earlier bypass: L95. `yandex.ru/internet` shows the provider's address (user's report), so `.ru` goes direct; `2ip.ru` shows the VPN's because it redirects to a `.io` name. Not yet checked: a reboot. The link is still the alwaysdata emergency entry, now carrying all non-Russian traffic.

**Server D (AWS) ended, 2026-12-22 (D-37).** D1 (Stockholm, t3.micro, created with `aws/aws-server.sh`) passed key-only login and SMOKE GO from the home line on both links (exit `<SERVER_D_IP>`, camouflage `<CAMOUFLAGE_D>`), then AWS flagged Xray as malware and reported it. Terminated and fully deleted (`list`: 0 resources exist). AWS is not used for VPN servers again. Next server: B (Webdock).

**Server C: excluded (D-33, user, 2026-12-22).** Still ADDRESS ONLY from the home line on 2026-12-22 (`mac/block-scope.sh`); unlike 2026-12-10 the trace now leaves Russia and dies after the Stockholm exchange. Not used anywhere new; renewal not planned. Next server: B ([New server](NEW-SERVER.md)).

**DLINK-TW11 (2026-12-21): done, unplugged and kept.** Standard D-Link 1.0.5 instead of the operator's MTS build; no MTS left in the flash; TR-069, WPS, UPnP, remote access and update checks off; on the provider's line with TPLINK-2195's MAC: cable 70-76 Mbit/s down, 45 up, the same as TPLINK-2195 (the line is the limit); Wi-Fi 51-68 on 2.4 GHz. [Runbook](DLINK-TW11-RUN.md). The Mac's `Duality.Socks` tunnel can take the default route (L92): off before any direct test.

Real addresses, hostnames and the camouflage site are placeholders here; real values: `.private/sealed/servers.md`.

## Gates

| Gate | Question | Result | Evidence |
|---|---|---|---|
| 0.1 | Employer allows working from Russia and tests on RU-PC? | **OPEN** (user's action) | none |
| G0 | RU-PC usable and representative? | **PASS (provisional)**: tools run, regular RU ISP, filtering visible (Instagram/YouTube/X timeout, LinkedIn TLS fail), no proxy/inspection. Overnight uptime later proven by the 12 h monitor (no gaps). | `windows/phase0-EXECUTED/RESULTS/EVIDENCE-phase0-quick-20261105-210922.txt`, line checks in phase1 evidence |
| G1 | Two or more hosters reachable? | **PASS**: Time4VPS (LT) and BuyVM (LU) full 2 MB downloads. Vultr partial (Frankfurt freeze at 15 957 bytes, Amsterdam unstable, Stockholm/Warsaw OK). Hetzner, OVH, Linode fully blocked. HostHatch/Leaseweb inconclusive (bad test URLs). | `windows/phase1-EXECUTED/RESULTS/EVIDENCE-phase1-hosting-20261105-214320.txt` |
| 2a (server A) | Is <SERVER_A_IP> usable from RU? | **PASS**: ports 22/80/443 open 3/3; HTTP, HTTPS no-SNI and HTTPS SNI each 3/3 full 8 MB, 10-21 Mbit/s, no freeze. | `windows/phase2a-EXECUTED/RESULTS/EVIDENCE-phase2a-ipcheck-20261105-232638.txt` |
| G2 | VPN protocols survive from RU (both servers, + monitor)? | **SERVER A: PASS** (2026-11-08/09). Phase 2b: 4/5 variants, Vision 3/3. Monitor (D-18): 12 h 02 m, 289 cycles, both links 289/289 OK (100 %), office line 100 %, no gaps (keep-awake worked), evening 2 h 50 m covered, no errors; median 1 MB speed Vision 7.2 / XHTTP 11.1 Mbit/s. Keys rotated afterwards (D-19). **SERVER C: tests 1-2 PASS from Russia** (Mac kit, 2026-12-08, daytime): smoke GO in 10 s; Vision passes with xray chrome/firefox and sing-box firefox, XHTTP with every xray fingerprint, about 40-49 Mbit/s on 20 MB; three Vision variants (xray safari, sing-box chrome and safari) carried the exit check and 20 MB and then timed out on every site (L72). **Long-period evidence (2026-12-08/09, Python probe on the Mac): Vision 216 of 216 cycles over 9 h overnight (100 %),**
`evidence/rupc-mac-2026-12-09/`. **Test 3 (the evening 19:00-23:00) still to run** (`docs/RU-PC-RUN.md`). **Open: server B** (D-17). | `windows/phase2b2c-EXECUTED/RESULTS/EVIDENCE-phase2b-tunnel-20261108-195210.txt`, `windows/phase2b2c-EXECUTED/RESULTS/EVIDENCE-phase2c-monitor-20261108-200950.txt`, `evidence/rupc-mac-2026-12-08/` |
| G3 | Works on 2+ real home ISPs (friends)? | NOT STARTED | - |
| G4 | Work laptop needs a router? | NOT DECIDED. Known: GlobalProtect portal `<EMPLOYER_GP_PORTAL>` (<EMPLOYER_GP_PORTAL_IP>, the employer's company AS, DE) answers HTTPS from RU (prelogin HTTP 200). GP tunnel (IPsec UDP 4501) untested. AWS Client VPN is OpenVPN-based (OpenVPN blocked in RU since Feb 2026); its endpoint/proto not yet known. AWS EC2/S3 in 6 regions reachable from RU-PC without throttling. | phase0 quick evidence |
| G5 | Router stack + twin pass? | **UNIT 1 PASS** (BERYL-7C95, 2026-12-06): OpenWrt 25.12.6 + Podkop from the offline kit, V1/V2/V4/V5/V7 passed, repeater works, speed series done (D-25). **BERYL-150F** completed guided setup on 8 December and split routing on 11 December. Duality remains untested on hardware. | `evidence/router-2026-12-06/`, `evidence/speed-2026-12-06/` |

## Server A (Time4VPS, <SERVER_A_IP>): DISPOSED

**Disposed (user, 2026-12-07):** not renewed (D-23); the address is no longer ours and may go to another customer.
Never connect to it, list it in a client, router or check, or allow it anywhere; its links and SSH host key are void.
Its redaction rules stay in `.private/sealed/redact-map.tsv` so old evidence stays redacted.

**Not renewed (D-23, 2026-12-03):** period ends 2026-12-04; server C takes over. Load tests 2026-12-03: 2 GB at
32.6 Mbit/s on one stream (74 % of direct), 55.2 Mbit/s on four, server stable.


- Ubuntu 24.04.5 after `apt-get upgrade` + reboot on 2026-11-08; IPv6 also present (<SERVER_A_IPV6>).
- SSH key-only login verified again 2026-11-08 (`sshd -T`: permitrootlogin without-password,
  passwordauthentication no, kbdinteractiveauthentication no). Root password set by the user for the
  Time4VPS emergency console (stored in the password manager).
- Phase 2a test web server stopped 2026-11-08 (ports 80/443/8443 were free before setup).
- **`setup-server.sh` DONE** (v1.1 failed at Xray start: config permission; v1.2 completed 2026-11-08,
  run timestamp 20261107-215823 UTC). Xray 26.10.31 runs as user `xray`, listens on 443 (Vision)
  and 8443 (XHTTP); ufw allows 22/443/8443 (v4+v6); fail2ban active; unattended upgrades on; BBR.
  Evidence: `evidence/EVIDENCE-phase2b-server-20261107-215823.txt` (header shows "v24.04.5 LTS":
  version-variable bug, fixed in v1.3).
- **Reality camouflage site: <CAMOUFLAGE_A>** (<CAMOUFLAGE_A_IP>, same /24).
- **Keys rotated 2026-11-09** (`server/rotate-keys.sh` v1.0): old links (client ID `...fe0c`) were on a third-party
  machine and are now dead; new client ID ends `...4831`. Evidence: `evidence/EVIDENCE-rotate-keys-20261109-055215.txt`.
  Links in `/root/vpn-links.txt` and the user's password manager.
- **Health 2026-12-01** (`health-check.sh` v1.0): no memory or disk leak (Xray 35.7 MB after 22 days; 1.57 GB RAM
  available; disk 15 %). Open: journal without a size cap, a kernel update waiting for a reboot, Xray 26.10.31 while
  26.11.9 is released. **Baseline applied 2026-12-01** (`harden-server.sh` v1.0, 0 warnings; 53 updates; rebooted
  into the new kernel; the check after the reboot at 17:32 UTC: kernel 6.8.0-151, nothing pending, journal under the cap). Open: Xray update.
- Management from the work Mac: it is employer-managed (MDM) and GlobalProtect must be
  disconnected (menu bar) for direct SSH; do not disable the GP network extension.
  The agent's guard blocks remote shells; the user runs server commands (LESSONS L17).

## Server C

**2026-12-10: C's address is unreachable from Russian networks; C itself is up.** From the home line (router VPN paused:
the user's statement, not in the log; `mac/block-scope.sh` v1.1, `evidence/EVIDENCE-block-scope-20261210-140300.txt`): C silent on 22, 443 and
8443 and to ping, 4 of 16 /24 neighbours and 5 of 24 nearby /16 addresses answer (ADDRESS ONLY). From abroad through
another VPN (`mac/check-server.sh`, `evidence/EVIDENCE-check-C-20261210-142040.txt`): ports 3/3, key login, Xray active
since 2026-12-08 22:19 EET with no restart and no error lines; traffic 56 GiB on 12-09, 13 MiB on 12-10 (to 16:20 EET).
The user (2026-12-10): other Russian providers that reached C 24 hours earlier no longer do. Ping and SSH are silent
too, so the block is on the address, not on the VPN protocol. HYPOTHESIS 80%: the national filtering (TSPU), not one
provider. What drew it is unknown. Options: a new address for C, server B, alwaysdata stand-by.
**Range scan, 2026-12-10 15:17/15:19 UTC** (`mac/range-scan.sh`, real answers only; raw logs private: they name
neighbouring addresses): through a Lithuanian VPN 71 of 254 addresses in C's /24 answered on 80 or 443, C included (443:
the camouflage site, passed on by Reality); from the home line (websites saw the provider's address) every one of them
answered again on 80 and 443 **except two: C and one other address**, both silent at TCP from Russia. Both look like
VPN servers from outside: 443 answers, no web site on 80. Three other addresses of that look still answer from Russia.
So the block is per address, aimed at single servers, not at the range or the hoster. Port 22 through the Lithuanian
VPN answered nowhere (0 of 254, while 73 answer from Russia): that VPN does not carry this scan's port 22; ignore it.
**Capture on C, 2026-12-10 15:45:51-15:48:13 UTC** (`server/syn-watch.sh`; raw logs private): three connection
attempts to 443 from the home line at about 15:46:46 (`mac/path-compare.sh`) never arrived; nothing from any source
arrived in the window except the next SSH session from abroad, which the same capture recorded (so it was live). The
packets die **on the way to C**, while the neighbours' packets take the same way and arrive. C's address is not on
Russia's published blocklist (antifilter.download ip.lst and subnet.lst, read the same minute).
**Trace, 15:52 UTC** (`mac/path-compare.sh` v1.1, ICMP, the router's VPN paused): the neighbour's path runs through
the home provider (first answering router at hop 3), a Russian backbone, a Stockholm exchange and Lithuanian networks
to the hoster (hop 18); C's path gets no answer after the router, **not even from the provider's own router at hop 3**.
So packets to C are dropped between the router and the provider's first answering router: inside the home provider's
network, where the filtering equipment sits.
**Second trace, 16:00 UTC, a mobile operator** (phone hotspot: no router, no VPN, another public address): C's packets
pass the operator's hop 9 and die before its next router (hop 10, in the same city), which the neighbour's packets
pass on their way to Stockholm and Lithuania. **Proven:** on two unrelated Russian networks packets to C's address are
dropped inside the Russian operator, not at the router, C or the hoster. HYPOTHESIS 95%: the state filtering
equipment (TSPU), the one mechanism applied at every operator at once.
**Likely trigger** (HYPOTHESIS 70%, FACTS 2026-12-01 report): Russian services are required to report the VPN addresses
their users come from; the router and the phone sent everything through C, Russian apps and sites included.

Bought 2026-12-02 at Time4VPS (same hoster as A, so no hoster diversity: B stays the second hoster). Purpose: run
the whole kit on a pristine machine and find its weak points. Ubuntu 24.04 installed, our SSH key added, pristine
health snapshot taken. 2026-12-02: baseline done (0 warnings, key-only SSH proven both ways), test web server v2.0
checked from Georgia. **Phase 2a from Russia parked** (user, 2026-12-03): C tests the kit, A at the same hoster passed
2a; Phase 2b from the Russian PC covers C if it is ever used. 2026-12-03: test web server stopped (firewall
rules undone); `setup-server.sh` v1.5 completed (Xray 26.11.9, camouflage `<CAMOUFLAGE_C>`). Next: links into the password
manager, load test. Record: `server/EXECUTION-RECORD.md` (Server C).

**Client on the personal Mac (2026-12-05):** v2rayN 7.25.6 (Xray 26.10.10) on macOS 26 connects to C over the
Vision link; websites see C's address (`docs/V2RAYN-MACOS.md`).

**C stopped serving (2026-12-05, about 14:37 UTC; L55):** every client and port times out ("context deadline
exceeded"), while ports are open, Xray is active with no restarts or errors, and the health check is clean. A plain
TLS visit to port 443 is never answered; from C, its camouflage site cannot be reached (lookup gives its IPv6 and
IPv4 addresses; nothing answers within 10 s), while the same site answers the Mac in 0.15 s. A works at the same
time. Cause named by `server/reality-check.sh` (16:13): C could not reach its camouflage site. 16:30 moved to a
neighbour VPS by its default name (failed in windows the same evening, L59); 20:02 UTC moved to a self-steal-like
neighbour picked by `find-camouflage.sh` (`<CAMOUFLAGE_C>`): both ports relay, links' sni in line (L60). Keys and client
IDs unchanged; clients need the new SNI.

**From Russia (2026-12-07):** the user confirmed C works from the Russian PC (user's statement; no evidence file in
the repository, so variants, duration and speed are not recorded).

**Phone (2026-12-08, home Wi-Fi, user's report):** v2rayNG 2.3.15 on the user's Android with C's two links as they are
(fingerprint firefox): 443 exit C, instagram and youtube open, 10 min video without stops, reconnect ok; 8443 exit C, both
sites open. **Mobile data in Russia (2026-12-09, Beeline 4G, user's report):** exit C, instagram and youtube open,
10 min of video without stops, reconnect within seconds (`docs/PHONE.md`; the Vision entry, port 443).

**From Russia, Python probe on the Mac, overnight (2026-12-08/09, 9 h, `evidence/rupc-mac-2026-12-09/`):** the Vision
link through C: 216 of 216 cycles OK (100 %), no gap, no outage, 20 MB 36 of 36 (median 66 Mbit/s), 1 MB median
10.6 Mbit/s. Not a test-3 pass: it ran 20:26-05:27 UTC, so no evening hour (19:00-23:00 local) was covered. The
second link in probe.ini was server A's old XHTTP link (A is disposed): 0 of 216, as it must be; C's XHTTP link
worked on the user's phone on the same network meanwhile (user's report). Test 3 still to run, from before 19:00, with
C's two links (L79; probe.ini fixed by the user 2026-12-09). Raw copies not kept: the masked ones are the record (user).

**From Russia, Mac kit (2026-12-08, 12:40-13:04 local):** `evidence/rupc-mac-2026-12-08/`. Smoke test GO (10 s). Full
test PASS for both links: Vision (443) passes with xray chrome and firefox and with sing-box firefox (the router's
engine with the links' fingerprint); XHTTP (8443) passes with xray chrome, firefox and safari (sing-box has no XHTTP).
Every passing variant: exit address C's, instagram 6/6, 20 MB complete (37-49 Mbit/s), blocked sites 8/10 (facebook and
web.whatsapp answer HTTP 400 through the tunnel). Three Vision variants (xray safari, sing-box chrome, sing-box safari)
brought the tunnel up, showed C as exit and completed 20 MB, then every site timed out (L72). Monitor (test 3) not run.

## Split routing: first check (2026-12-11)

`mac/routes.sh` from the home line, router VPN paused (confirmed by the router's own mark): **YouTube unreachable**
(youtube.com and www: no connection); **AWS**: aws.amazon.com no connection; signin, STS and S3 open TLS, then no data
(the throttling pattern); the console's front page answers (a short redirect only). Russian controls reachable (ya.ru;
gosuslugi.ru answers with Russia's own certificate: reachable, misjudged by v1.1, L86). The state file stays private.

## Split routing on BERYL-150F (2026-12-11, plan R4)

Pushed: split routing with one listed domain (the marker ifconfig.me), no Podkop list (`routes.sh` v1.5). Route check
with the router's VPN on: **proven** that the router answers the Mac's lookups (its only resolver) and gives the listed
name an address in Podkop's fake range (198.18.0.3); the listed marker failed its TLS handshake (into the VPN, server
C dead: consistent). **R4 passed** (route-check v1.1, 09:57 UTC): the direct marker (checkip.amazonaws.com, not listed)
showed the provider's address, so everything not listed goes direct; the listed marker was sent to a fake address that
only Podkop's engine takes, so it went into the VPN path and failed at the dead server. api.ipify.org timed out from the
home line (Cloudflare); route-check v1.2 tries several echoes and skips listed ones.
**Through a server, 10:24 UTC:** BERYL-150F got the alwaysdata XHTTP link (`podkop-set.sh` v1.1, split routing kept);
route-check v1.3: **ROUTED**: the listed marker came out at an alwaysdata IPv6 address (2a00:b6e0::/32, alwaysdata's
published range), the direct marker at the provider's address. The routers' engine works through a web host's front
from Russia, as proven locally (test-engine-front.sh). The fallback is for emergencies only (EMERGENCY-ALWAYSDATA.md).
**All of .com through the VPN (D-31), 10:34 UTC:** BERYL-150F got 21 white entries (com, the AWS suffixes, the marker,
YouTube's names, the Russian .com services set vpn-ru by the user) plus Podkop's youtube list, and a black list of 2
(gosuslugi.ru; userapi.com, VK's image domain, added by itself). route-check v1.3: ROUTED (listed through alwaysdata's
IPv6 address, direct at the provider's; the .com echoes skipped, ident.me used). Server: alwaysdata, against its rules
and the 1 GB a day limit at this volume: server B is meant to take over.

## Duality on BERYL (2026-12-16, six profiles confirmed in Lima)

**01–04, 06 and 07** passed HTTPS 204 and changed the public IPv4 compared with the VM baseline.
All seven [Trojan](GLOSSARY.md#g-trojan) profiles used WebSocket with TLS. Profile 05 reached HTTPS but
showed the baseline address. Exclude it. The engine accepted the seven-member URLTest configuration.
Failover and router operation remain untested. Neither router changed. The dedicated VM is stopped.

The [Lima validator](../mac/duality-validate.sh) took the bot connection URL through a hidden Mac dialog.
It saved only results. Numbers are positions within that one response. At transfer time, revalidate and
provide a private way to copy a passing link from the same response. Do not select by a previous number.

Separate offline tests with synthetic Trojan and VLESS links produced identical Podkop outbounds from
the installer and a profiles-only import. Starting in proxy/URL mode, one profile needed only
`main.proxy_string`. A group needed only `main.proxy_config_type` and `main.urltest_proxy_links`.
The profiles-only import preserved split lists, DNS, exclusions and the pause marker.
[Plan](src/pages/duality-beryl.html) · [Live and offline Trojan checks](../evidence/EVIDENCE-duality-lima-20261216.txt) ·
[Original VLESS comparison](../evidence/EVIDENCE-duality-config-20261216.txt).

## Shared HTTPS front (test, 2026-12-10)

A one-off test on alwaysdata (whose rules forbid proxies; the user's own risk, not for use): VLESS + XHTTP
(`packet-up`) behind the host's HTTPS passed from the home line in Russia, 1 MB at 8.1 Mbit/s. Meaning for the plan:
an entry behind a shared front (a CDN or a host that allows proxies) is a working way past address blocks such as
C's. The alwaysdata site is to be switched off after the test.

## Server B

Not purchased yet (2026-11-24); to be bought before departure, from Georgia (D-14). Choice (D-21): Webdock VPS Essential, Denmark, monthly, clean Ubuntu 24.04.
Fallbacks: HostHatch Sweden/Netherlands, then Vultr Stockholm (hourly; destroy and recreate if its address fails
Phase 2a). BuyVM dropped: community data shows it frozen on a home ISP and Beeline (FACTS, market check 2026-11-12).
Before `setup-server.sh` runs on B: v1.4 refuses ports 443/8443 held by another process (L27).

## Router

Decision: GL-MT3000 (Beryl AX) only. Global units unavailable (Georgian pilot and Russian Global orders: ~1 month,
not guaranteed), so CN units are accepted as MAIN after Wi-Fi checks W1-W3 (D-22). **2026-11-24: two new CN units
ordered** from two sellers via Avito Delivery to a pickup point, expected in the first week of December: MAIN
(cable only: needs a 5 V / 3 A USB-C charger; the seller may preinstall OpenWrt, which we replace through recovery
mode) and SPARE (adapter included, 3-month Avito Guarantee: test on stock firmware within the guarantee, flash later).
Both label photos genuine-looking (GL-MT3000, CN, MAC prefix 94:83:C4). **First unit inspected 2026-12-05**
(`docs/history/BERYL-7C95-STOCK-INSPECTION.md`): stock GL.iNet firmware (OpenWrt 21.02-SNAPSHOT, kernel 5.4), board
`glinet,mt3000-snand`, country code CN, 491 MB RAM, admin page at 192.168.8.1. OpenWrt 25.12.6's image lists
`glinet,mt3000-snand` among its supported devices, so the stock Local Upgrade (path A) should accept it. No hardware test before departure. Manual setup: Router setup tab of `docs/index.html` (OpenWrt 25.12.6 + Podkop 0.7.24; image and
packages cached in `.private/work/downloads/router-kit/`). Arrival check: Router arrival check tab.

**Names (user, 2026-12-06):** BERYL-7C95, BERYL-150F, TPLINK-2195 ([glossary](GLOSSARY.md#g-units)).
**BERYL-7C95 set up and verified (2026-12-06):** OpenWrt 25.12.6 (flashed earlier through its own Wi-Fi), own LAN
10.77.0.1 (the first try was discarded at the reboot, L61), behind TPLINK-2195's LAN socket (the provider's line
itself is tied to TPLINK-2195, L62), Wi-Fi WORK on both bands with region RU in force (W1-W3 passed: MAIN), Podkop
0.7.24 with podkop-engine 1.14.6-pdk from the offline kit, everything routed through server C: V1, V2, V4, V5, V7
passed (about 47 Mbit/s), and as a repeater on TPLINK-2195's Wi-Fi with no cables (about 47 Mbit/s). Open: V3/V6 by
hand, the backup archive. **BERYL-150F** subsequently completed guided setup on 8 December. See the later records below.

**Speed series, first run (2026-12-06, medians, `docs/SPEED.md`):** BERYL through the VPN 66.7 Mbit/s (Google) / 55.1
(Selectel) by cable, 58.4 / 52.0 on WORK (Mac link 780-867 Mbit/s at 5 GHz); TPLINK-2195 without VPN 48.8 / 74.2 by
cable, 34.0 / 51.6 by Wi-Fi; v2rayN on the Mac 47.6 / 43.1. The VPN engine used 8 % of one core; BERYL's WAN link to
TPLINK-2195 runs at 100 Mbit/s. OVH and Hetzner are reachable only through the VPN. The repeater, after
`join-wifi.sh --repair` removed a second Wi-Fi client entry (L64, L66): 47-59 Mbit/s through the VPN, link 216/243
Mbit/s (before: 1 Mbit/s, downloads 2-4 Mbit/s). BERYL straight on the provider's line, wearing TPLINK-2195's WAN MAC
(its own is not let through, L62): WAN link 1000 Mbit/s, through the VPN 59.6 / 57.3, OVH 65.9, Hetzner 63.4, about the
same as behind TPLINK-2195 (66.7 / 55.1 at 100 Mbit/s): the 100 Mbit/s sockets are not what limits the VPN today.
Decided: BERYL stays behind TPLINK-2195 (D-25). **BERYL-150F prepared (2026-12-07):** kit and image checksums
verified, the router scripts reviewed and fixed (L68), every one tested in the OpenWrt container, the MODE switch as an
optional VPN pause (`router/mode-switch.sh`); the run order: `docs/BERYL-150F-RUN.md`. Charts and conclusions: the Speed results tab
(`docs/src/gen_speed.py`, data `evidence/speed-2026-12-06/`). Open: cleanup on BERYL.

**BERYL-150F test session (2026-12-09, `.private/work/BERYL-150F-PLAN.md`):** the switch handler v1.1: 2-7 s per
flip (4 rounds); paused: Podkop's autostart off, sing-box not running, its ports closed (the pause note shown); resumed:
ALL PASSED (20). Memory available about 358-360 MB of 485 MB on and paused alike (sing-box itself about 24 MB while it
runs, 0 % of a core): pausing saves no memory worth measuring. `wan-mac.sh` v2.0 on the real router: set, the same
address in another form UNCHANGED, the history, restore, restore N, factory, multicast refused; the built-in address read
from the factory data; odd separators (`%`, `_`) were refused: v2.1 accepts any. Its WAN link: 1000 Mbit/s; it is
on the provider's line wearing TPLINK-2195's registered MAC (its own is not let through: NO WAN ADDRESS / line tied to
another device), so TPLINK-2195 must not be on the line at the same time (user's setup). Cleaned up (`cleanup.sh --apply --configs`: 9 leftovers and the
2 package defaults, which held the same settings); a current backup (switch v1.1, `wan-mac` v2.0 and its history) is
in the password manager (user, 2026-12-09).

**BERYL-150F set up (2026-12-08):** the guided setup passed all 13 steps (second attempt, after L76); LAN `10.77.0.1`; the
MODE switch: no-dot side = VPN on (reported `pressed`), dot side = paused, 4-7 s per flip (handler v1.0; v1.1 corrects
drift, to be installed). **BERYL-7C95 maintenance window (D-28, 2026-12-08), then frozen again (D-29):** own LAN
`10.77.1.1` (Podkop's routed range `10.77.1.0/24`, ALL PASSED); the MODE switch with handler v1.1 (no dot = VPN on,
`pressed`; 4-8 s per flip; `button-probe.sh` showed the events arrive); the 160 MHz trial reverted to 80 MHz: no gain
through the VPN (61-66 Mbit/s at both widths, about 60-66 set by server C's path) nor with the VPN paused (best runs:
Selectel 109 Mbit/s at 80 MHz, 103 at 160; the direct line varied from 14 to 109 within minutes), and 160 MHz showed
delay spikes to the router (65-68 ms). The trial's first version also set the Wi-Fi key, mistyped: devices were
refused until the key was set again (L78; fixed: `wifi.sh --set-width`). Open: its WAN still wears TPLINK-2195's MAC
(borrowed 2026-12-06, not restored; harmless behind TPLINK-2195, D-28; 2026-12-09 `wan-mac.sh --show`: in use and set =
TPLINK-2195's, built-in = its own as recorded; the restore when due: `wan-mac.sh --factory`, v2.0). 2026-12-09: the user installed `wan-mac.sh` v2.0 on it (`--install`: the tool only, no address change);
its real-router test runs on BERYL-150F first (plan in `.private/work/BERYL-150F-PLAN.md`); then frozen again. A current backup after these changes is
in the password manager (user, 2026-12-09). Unexplained: Selectel at 107-109 Mbit/s is more than the 100 Mbit/s WAN link `perf.sh`
reported on 2026-12-06 allows: either that link now runs faster or the measurement over-reports (to settle: `router/perf.sh`).

## Known issues and lessons

All problems met so far, their fixes and the rules they left: `docs/LESSONS.md`.
