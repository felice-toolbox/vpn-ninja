# Next steps · 16 December 2026

## 1. Set up Duality on BERYL-150F first

**Start here next session (D-32).** Follow the [numbered setup plan](src/pages/duality-beryl.html#session)
one step at a time. The handbook opens the [same checklist](index.html#duality-session).
Use the test [BERYL](GLOSSARY.md#g-units) at `10.77.0.1` with its existing OpenWrt, Podkop, DNS,
split lists, exclusions and MODE behavior. Keep the work laptop disconnected. Leave BERYL-7C95 frozen.
No reflash, kit install or vendor installer. Under D-31 the VPN list includes `com`. Preserve the direct
exceptions and use `ident.me` as the direct check after confirming it is still unlisted.

**First engineering task, before asking for the subscription.** The [validator](../mac/duality-validate.sh)
v1.0 and its [guest worker](../mac/duality_validate.py) deliberately discard all profile links. Add and
test an opt-in private transfer for **one** currently passing [Trojan profile](GLOSSARY.md#g-trojan).
Keep normal validation summary-only.

1. Add synthetic cases in [the validator tests](../tools/test/test_duality_validate.py) first. Cover mixed
   results, changed feed order, no passing entry, cancellation, timeout and cleanup. Reject any selection
   with failed decoding or configuration, an unsafe endpoint, missing HTTPS 204, or unchanged or unknown IPv4.
2. In one fetch, keep the original selected URI in memory. Offer a local, user-controlled paste into LuCI
   only after the control and that entry pass. Show the selected exit privately for the same-family
   comparison in step 10. Keep the private channel separate from the report and
   `tee`. Never print the link, store it in a file, put it in arguments or send it to chat. Clear temporary
   paste data after use or cancellation. Check [podkop-check.sh](../router/podkop-check.sh) too. Its current
   output filter explicitly covers VLESS. Test that Trojan links and passwords cannot reach either the
   normal or failure log before running it on the new configuration.
3. Run the unit tests below, Bash syntax checks and ShellCheck. Exercise the transfer end to end with a
   synthetic Trojan link in Lima. Verify the pasted bytes and absence of secrets in all output. Commit the
   tested change with its updated usage before live validation. No real link is needed for this work.

```sh
python3 -B -m unittest discover -s tools/test -p 'test_duality_validate.py' -v
```

**Then run the [router checklist](src/pages/duality-beryl.html#connect).** The user runs the router
commands on the personal Mac. Record the baseline and backup before editing. Use the hidden Mac dialog
for the bot connection link. The [six passes on 16 December](../evidence/EVIDENCE-duality-lima-20261216.txt)
are historical positions only. Revalidate once and transfer from that same response. Never reuse the old indexes.

**Done when** one new profile works on the listed site, the unlisted site still exits directly, the
original routing and DNS are intact, and MODE pause, resume and reboot checks pass. Otherwise follow
[rollback](src/pages/duality-beryl.html#restore) and record where the run stopped. Redact evidence and
update STATUS, this queue, the cold-start pointers and the handbook. Multi-profile failover is a later trial.

## Backlog after the Duality trial

The remaining items retain their original reference numbers. The earlier
[split routing and fallback plan](PLAN-FALLBACK-ROUTES.md) is separate. Its pending changes and
Server B follow the Duality trial.

**Next after the trial: a profiles wrapper for the BERYL routers** (user, 2026-12-21). One
[profiles file](GLOSSARY.md#g-profiles) to switch providers and profiles while keeping split routing, and torrents
only without the VPN. Proposal and four open decisions: [PLAN-BERYL-WRAPPER.md](PLAN-BERYL-WRAPPER.md). Nothing is
built before the user approves it.

0. **Split routing (D-30 and D-31)** passed with the expanded lists on BERYL-150F on 11 December.
   Keep the work laptop disconnected until its direct exclusion has been verified.
0a. **Clients without Russian services in the VPN (D-30, L83)**: change V2RAYN-MACOS (no V4-Global) and PHONE to routing
   that keeps Russian services direct (or their browser versions without the VPN); needs a tested rule set.
0b. **Make `tools/test/test-smoke-links.sh` self-contained** (found 2026-12-10, corrected 2026-12-11): its "pass" cases
   fail, differently on different networks (tunnel up but no download; no tunnel), because its throwaway Reality server
   needs a real camouflage site on the internet (www.microsoft.com). The earlier note blamed Xray refusing private targets:
   wrong, the test server already allows Docker's host range (finalRules). Fix: a local TLS server (nginx in Docker, as in
   `test-engine-front.sh`) as the camouflage target. The other cases and the link library's own tests pass.
1a. **Server B** (Webdock, D-21, [runbook](NEW-SERVER.md)) remains in the backlog. A second server would
   reduce dependence on C. Test B from Russia with the Python probe
   (`probe/`, D-26; on Windows its first run is also the Windows test), then B's Vision link next to C's in Podkop on
   both routers with automatic switch-over (URLTest; BERYL-7C95 needs a freeze exception for it, D-29).
2. *(Parked with server C.)* **Server C's evening monitor** (test 3, [RU-PC-RUN.md](RU-PC-RUN.md) step 2 or the Python probe): smoke test first
   (`GO` for both links), then from before 19:00 local past 23:00. probe.ini is fixed (L79). The overnight run of
   2026-12-08/09 (Vision 100 % for 9 h) is the long-period evidence; only the evening is missing.
3. **Server C: parked** until the hoster's support answers (terminated; user, 2026-12-25). No renewal or checks before that. Its paid period ends 2027-01-02.
3b. **DLINK-TW11: done 2026-12-21** ([runbook](DLINK-TW11-RUN.md)): moved from the operator's MTS 4.0.7 to D-Link's standard 1.0.5, proven free of MTS in its flash, remote services off and proven, measured on the provider's line (cable 70-76, Wi-Fi 2.4 GHz 51-68 Mbit/s). Unplugged and kept as it is (user). Not a VLESS router (D-06 unchanged). Not measured: its 5 GHz.
4. Optional, quick: the phone's XHTTP entry (8443) on mobile data; other Russian operators (MTS, MegaFon, Tele2).
5. Later: **G4** (GlobalProtect and AWS Client VPN on the work laptop behind BERYL; gate 0.1, the employer's approval,
   is the user's); **G3** (friends' home lines); AmneziaWG 3.1 on server B; BERYL-7C95's WAN MAC restore
   (`wan-mac --factory`) before TPLINK-2195 goes to bridge mode or BERYL-7C95 onto the provider's line (D-28); why
   BERYL-7C95 measured 109 Mbit/s over a 100 Mbit/s WAN link (`router/perf.sh`, read-only, at its next window).

**Done since 2026-12-07** (details in STATUS): server C from Russia (smoke and tunnel test PASS; 9 h overnight Vision
100 %); the phone through C on home Wi-Fi and on Beeline 4G; BERYL-150F set up by the guide (13 steps), the MODE switch
v1.1 on both routers (2-8 s per flip), `wan-mac` v2.1 proven on BERYL-150F, both routers cleaned and backed up;
BERYL-7C95 at `10.77.1.1`, frozen again (D-29); 160 MHz closed (stay at 80 MHz); the Python probe (D-26); the private
folder's sealed/work layout; the commit check blocks every IPv4, IPv6 and MAC address except a whitelist.

**The routers:** BERYL-7C95 `10.77.1.1` (working router, frozen, behind TPLINK-2195); BERYL-150F `10.77.0.1` (test
unit; on the provider's line wearing TPLINK-2195's registered MAC: TPLINK-2195 must not be on the line at the same
time). Every change is tried on BERYL-150F first.

1b. **BERYL-150F leftovers from its run order** ([BERYL-150F-RUN.md](BERYL-150F-RUN.md)): not recorded as run yet: the
   second runs of `set-lan.sh` / `wifi.sh --apply` / the kit install (each must change nothing), and `join-wifi.sh`
   (join, `--status`, `--repair`, `--forget`).
2. **Generic runbook in `guide/`** (merged 2026-12-08; keep it in step with what is proven): new documentation for anyone setting up the same
   kind of system for any country and situation, built from everything proven here. Principles:
   - **Same as now:** a reader with no network knowledge; every procedure as prepare, act, check, expected, if
     unexpected; each task by script and by hand; one topic per page, linked, not repeated; exact addresses and commands;
     what is proven and what is not, marked.
   - **Generic, not this case:** no dates, countries, providers, hosters, device names or people. Engineering terms
     instead: "restrictive network" (filters or blocks traffic), "blocked site", "unreachable service", "the home router"
     (the box on the provider's line), "the travel router", "the VPN server", "the camouflage site", "the provider's line
     tied to one device", "a network that blocks a CDN at times". Values as placeholders (`<SERVER_IP>`, `<ROUTER_LAN>`).
   - **Reviewed structure:** start from a map (what the parts are, which order, where you are), then build-once
     procedures (server, client, router), then operate (checks, speed, maintenance), then troubleshoot (by symptom), then
     reference (scripts, terms, decisions with their reasons, lessons as general rules). The incidents met here become
     symptom entries and general rules, not stories.
   - The current `docs/` stays as this project's record; `guide/` is the reusable handbook (its own index, offline,
     built the same way).

## 0. Server A: check on 2026-12-03 after 07:00 EET

- `bash mac/check-server.sh --name C --ip <ip>`: the 2 security updates installed (health v1.2 shows the install run), and
  `bash mac/run-on-server.sh --name C --ip <ip> --script server/journal-report.sh -- --since 2026-12-03`: no `[UFW BLOCK]`
  and no Xray `accepted` lines on the day after the fixes (L43).

## 0a. v2rayN "own address" (L53): cause found 2026-12-05

- With Tun off, v2rayN had no system proxy set, so browsers went direct. Keep Tun on, or Set system proxy after
  each switch. If it still happens with Tun on or system proxy set: `bash mac/proxy-state.sh` at that moment.

## 0b. Router: sing-box version (L50, found 2026-12-03)

- OpenWrt 25.12.6's sing-box 1.13.21 cannot connect to our Xray 26.9.8+ servers (Reality). Upstream sing-box 1.14.7
  (`linux-arm64-musl`, in `.private/work/downloads/sing-box-1.14.7/`, digest checked) passes in Docker.
- Done 2026-12-05: the offline kit carries **podkop-engine 1.14.6-r30** (Podkop's recommended build) instead of
  sing-box 1.13; the router guide installs it. Still open: the test from a Russian connection (one report of
  sing-box 1.14.5 failing on some Russian networks).

## 0. Field check of every link (FIELD-CHECK.md), and server C's stall (L55)

- Run `docs/FIELD-CHECK.md` steps 0-7 on this computer; step 3 (`server/reality-check.sh`) on C first, to name why C
  stopped serving before anything on C is changed.

## 0c. Server C replaces A (D-23)

- Clients (phone apps, later the router) switch to C's links from the password manager before about 2026-12-05.
- Phase 2b for C from the Russian PC (tunnel test with C's links; package copied from `phase2b2c-EXECUTED`): C's
  address is in another /24 than A's, so A's passes do not cover it. **Done 2026-12-07:** C works from the Russian PC
  (user's statement; no evidence file in the repository).

## Server B (backlog, unblocked by D-17)

- Buy Webdock VPS Essential, Denmark, monthly, **clean Ubuntu 24.04** image, SSH key
  `.private/sealed/secrets/vpn_servers.pub` (D-21). If its address fails 2a: HostHatch Sweden/Netherlands, then Vultr Stockholm (hourly; destroy and
  recreate). Register from normal Georgian internet, no VPN, GlobalProtect disconnected (D-14).
- On purchase: add B's address and host to `.private/sealed/servers.md` and `.private/sealed/redact-map.tsv` before any commit.
- **Follow `docs/NEW-SERVER.md`** (steps 0-15; Phase 2a, step 10, is needed for B). Summary of the order, each from the computer with `bash mac/run-on-server.sh B <ip> server/<script>.sh [options]`:
  `harden-server.sh` (baseline; asks before upgrade, SSH, firewall, reboot), then Phase 2a, then
  `setup-server.sh` v1.5 (port check L27, access log off L43), then `bash mac/check-server.sh` (values from runbook step 0).
- Phase 2a for B: `server/test-web-start.sh` on B; new package `windows/phase2a-b-READY-NOT-RUN/` copied from
  `phase2a-EXECUTED` with `servers.txt` = `B <ip> <note>` (real IP filled in at build time from
  `.private/sealed/servers.md`; never committed).
- If PASS: `server/test-web-stop.sh`, then `setup-server.sh` v1.5 on B, then Phase 2b + monitor with B's links (package copied from
  `phase2b2c-EXECUTED`; consider monitor v1.2 first, item 2).
- Accept (G2 complete): at least one Vision variant passes on B; monitor >= 3 h incl. evening >= 97 % on B.

## 2. BUILD: monitor v1.2 (before the next Russian-PC session)

- Every 6th cycle (~15 min) add a large download (default 20 MB) per link, reported separately (OK count,
  median Mbit/s): the 1 MB check under-reads speed (TCP ramp-up) and cannot show a stall that only hits big
  transfers. Keep the per-cycle verdict on the small checks.
- Optional: rotate the fingerprint per cycle (chrome/firefox/safari) to catch fingerprint-specific blocks.
- Test in Docker as for v1.1 (see `docs/LESSONS.md`, "Testing Windows scripts on a computer").

## 3. BUILD: per-client IDs (`server/manage-clients.sh`) before any link leaves our devices (D-19)

- add/list/remove a named client UUID in the Xray config (both inbounds), validate with `xray run -test`,
  restart, verify, print that client's links; keep `clients.tsv` (name, created, expires) in `/root`.
- Testers (Russian PC, friends) get their own client; revoke it after the test instead of rotating everyone.

## 4. Friends (G3)

- Friend instructions in Russian: Hiddify (or Happ / v2RayTun), import link, test list, 30 min video,
  home Wi-Fi + mobile + evening, report ISP/operator/city/whitelist mode.
- Accept: passes on 2+ different home ISPs (ideally the one at the future address).

## 5. AmneziaWG 3.1 for phones; OpenVPN probe (G4)

- **Postponed (user, 2026-12-07)**: a friend was available, the test was put off. When it runs: on server B, not C
  (the Amnezia app installs Docker, which changes the firewall rules of the only server); C's check before and after if C.

- AmneziaWG: AmneziaVPN app on a personal device adds server A by SSH and installs **only AmneziaWG**
  (never its Xray container: port 443 conflict). Docker publishes the UDP port and bypasses ufw; confirm
  reachability. Test on friends' phones (the Russian PC cannot: no admin).
- OpenVPN probe (decides G4 for AWS Client VPN): temporary OpenVPN server on server B (UDP 1194 + a TCP port),
  OpenVPN Connect on a friend's phone in Russia, 10 minutes, then remove.
- G4 decision: if AWS VPN (OpenVPN) is blocked or GlobalProtect unstable -> router required (expected).

## 6. BUILD: router kit (pilot unit in Georgia, D-20)

- Pilot: when the Georgian unit arrives, arrival check, then the Router setup tab of `docs/index.html`, steps 1-7; record
  every deviation and replace the guide's UNVERIFIED notes with tested steps. Then build the script below on it.

- `router/` for GL-MT3000 on official OpenWrt 25.12.x: sysupgrade image(s) + recovery notes (U-Boot web
  recovery) + checksums downloaded in advance; offline copies of sing-box, Podkop, travelmate, luci apps.
- `setup-router.sh`: LAN 10.77.0.1/24, SSIDs WORK (full tunnel) and DIRECT, WPA2/WPA3 mixed, 2.4 + 5 GHz,
  non-DFS channels 36-48, 80 MHz, MSS clamping, Podkop URLTest over the Vision links of A and B
  (the kit also accepts an XHTTP member in an offline config check, FACTS 2026-12-16), DNS via tunnel,
  travelmate, admin password, no cloud management.
- Twin test before arrival: sing-box (Podkop's engine) on the Russian PC with the router's outbound settings,
  reusing the phase2b harness. Accept: passes like phase 2b.
- Verify Podkop compatibility with OpenWrt 25.12.x (apk package manager).
- Day-1 guide; the hardware check is the Router arrival check tab of `docs/index.html`.

## 6a. Wi-Fi 160 MHz on BERYL (user's question, 2026-12-08): later, only on evidence

LuCI offers 160 MHz for the 5 GHz radio; `router/wifi.sh --apply` sets 80 MHz (HE80, channel 36) on purpose. Do not
change it in LuCI: `wifi.sh --check` and its second run would then report a difference.
- **Why not now:** the Wi-Fi is not the limit. Through the VPN, server C's link sets about 40-50 Mbit/s (from Russia
  2026-12-08: 37-49 Mbit/s); without it, TPLINK-2195's sockets cap at about 94 Mbit/s (SPEED.md). An 80 MHz Wi-Fi 6
  link already carries several times that, so 160 MHz cannot raise any of these numbers.
- **What it would cost:** 160 MHz on channels 36-64 includes the radar (DFS) channels 52-64: the radio must listen
  for about a minute before it starts and must leave the channel when it detects radar, which drops every client for
  that time; the wider channel also meets more interference and reaches less far (general knowledge, not measured).
- **When to try it:** only if BERYL sits on a line faster than about 300 Mbit/s and `mac/speed-series.sh` then shows the
  WORK Wi-Fi below the cable (BERYL LAN) by a clear margin. Then: a `wifi.sh` option for the width (a version bump
  with a test, not a LuCI change), the speed series at 80 and 160 MHz in the same place, and a day of use to see
  radar drops in the router's log. Keep 160 only if it wins and no drop shows.
- **How (built 2026-12-08):** `mac/router-guide.sh` optional step **wifi160** (`--from wifi160`; Enter skips it):
  measures at 80 MHz, sets only the width with `router/wifi.sh --set-width 160` (over the cable, no key asked), measures again, compares, keep or back to `--set-width 80`. **Verdict (BERYL-7C95, 2026-12-08): stay at 80 MHz.** No gain at 160 MHz through the VPN (61-66 Mbit/s either way) or
  with the VPN paused (best 109 Mbit/s at 80, 103 at 160; the direct line itself varied 14-109), and delay spikes at 160
  (65-68 ms). Closed for this setup; reopen only on a line well above 100 Mbit/s with the Wi-Fi measured as the limit.

## 7. Purchases and dates

- Routers: **two new CN units ordered 2026-11-24** (D-22), expected in the first week of December at a pickup
  point. Watch the pickup-point storage period. At pickup: label = GL-MT3000, MAC address prefix 94:83:C4, no signs of
  opening beyond the seller's photo; confirm receipt only after that. Then the Router arrival check tab; MAIN:
  OpenWrt through recovery mode (step 1b) with our cached image, Wi-Fi checks W1-W3; SPARE: power-on test on stock
  firmware within its 3-month guarantee. Buy a 5 V / 3 A USB-C charger for MAIN (or use SPARE's adapter).
  Global orders remain open as a later upgrade.
- Own domain for self-steal (~$10/yr, Cloudflare Registrar or similar, non-.ru, privacy; DNS-only record):
  after server B; longevity upgrade, not urgent (neighbour camouflage passed from Russia).
  **BUILD** `server/setup-selfsteal.sh` then (Caddy on a local port, Reality dest/serverNames -> own domain,
  same keys, validate, evidence) and re-run 2b.
- Amnezia Premium: 7-14 days before departure.
- Server A: **not renewed** (D-23, 2026-12-03); its period ends 2026-12-04; suspended about 12-06, terminated about
  12-08, deleted about 12-12. Nothing on it needs saving (all evidence is in the repository; links die with it).
- Server C: paid until **2027-01-02**; renew monthly before then (manual payment), not yearly, until about a month
  of real use from Russia shows the address holds.
- Server B (Webdock): buy **before departure**, from Georgian internet without VPN (D-14), not from Russia.

## 8. Before departure and Day 1

- **Reminder for the user, before departure:** move every hoster login (Time4VPS, Webdock, and any later one) from
  the browser's saved passwords into the password manager: account email, password, 2FA secret or recovery
  codes, and the root password for the emergency console. Browser storage alone is lost with the browser profile
  or the work computer.

- Final Russian-PC test; monitor left running there; apps on phone and personal laptop with VLESS + AWG +
  Premium; secrets backed up (incl. `~/.ssh/vpn_servers` and its passphrase) in the password manager.
- Day 1: a foreign SIM may have no data/SMS for up to 24 h; phone/laptop via apps; first evening router setup.
- Employer approval (plan step 0.1) is the user's to obtain; nothing here is designed to hide the location.
