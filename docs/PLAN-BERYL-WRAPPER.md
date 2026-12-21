# Plan: a profiles wrapper for the BERYL routers, torrents direct (2026-12-21)

For the user, to approve before anything is built, and for the agent who builds it. Nothing here changes a router or a
server. It starts after the Duality trial on BERYL-150F ([NEXT-STEPS](NEXT-STEPS.md) item 1, D-32). Terms:
[glossary](GLOSSARY.md). Markers kept from the research: UNVERIFIED = not checked; HYPOTHESIS n% = inference.

## Goal

The user's request (2026-12-21): a small tool on the [BERYL routers](GLOSSARY.md#g-units) that installs and switches
providers and their profiles (VLESS of our own servers, Duality's [Trojan profiles](GLOSSARY.md#g-trojan)) from one
declarative file, turns profiles on and off, keeps split routing (D-30, D-31), and lets torrents run only without the
VPN. Duality's format was checked as the model.

## What exists and is reused

| Piece | Version | Role in the wrapper |
|---|---|---|
| [`router/podkop-set.sh`](../router/podkop-set.sh) | v1.1 | Stays for first setup and rollback. Its model is kept: link on stdin only, a minimal `uci batch` of differing keys, "ALREADY SET". Its limits: `vless://` on 443 only, no URLTest, always rewrites DNS. |
| [`router/podkop-lists.sh`](../router/podkop-lists.sh) | v1.2 | The routing applier, unchanged: white list, Podkop's `youtube` list, black list (exclusion section, D-31). |
| [`router/exclude-device.sh`](../router/exclude-device.sh) | v1.0 | Devices always direct (work laptop; torrent layer 1). |
| [`router/mode-switch.sh`](../router/mode-switch.sh) | v1.1 | The physical pause, unchanged. Header text "everything through the server" is stale since D-30. |
| [`router/podkop-check.sh`](../router/podkop-check.sh) | v1.1 | Check after each apply. Its filter covers `vless://` only; `trojan://` and `urltest_proxy_links` must be filtered before any Trojan profile is applied (open in NEXT-STEPS item 1; whether Podkop prints them is UNVERIFIED). |
| [`mac/run-on-router.sh`](../mac/run-on-router.sh) | v1.5 | Transport: one SSH session, one log, `--secret` hidden on stdin. Carries one line; a group needs several (HYPOTHESIS 80%: extend to multi-line stdin). |
| [`mac/routes.sh`](../mac/routes.sh) | v1.6 | Source of truth for split routing; the wrapper references it, never copies lists. |
| [`mac/duality-validate.sh`](../mac/duality-validate.sh) | v1.0 | Validates links in the Lima VM with the router's engine (decode-link, `sing-box check`, HTTPS 204, exit address compared, L90). Every link is validated there before it reaches a router. |
| [`mac/router-guide.sh`](../mac/router-guide.sh) | v1.7 | First setup stays here; later its step podkop could call the wrapper. |
| `router/kit-install.sh` | v1.1 | Unchanged. The wrapper adds no package. |

Proven offline (Podkop 0.7.24 in containers, tools/test/test-duality-config.sh): importing only the profile links
(`proxy_string`, or `proxy_config_type=urltest` + `urltest_proxy_links`) gives the same sing-box outbounds as the
vendor's installer and leaves lists, DNS, exclusions and the pause mark untouched. The vendor's installer is not used:
it routes the whole LAN through the VPN, rewrites DNS and restarts Podkop even while paused.

## Design (proposal)

**One [profiles file](GLOSSARY.md#g-profiles)** on the router, `/etc/vpnn/profiles.json` (root only, listed in
`/etc/sysupgrade.conf` so backups keep it, D-06). Format: JSON, read by `jq`. jq is a dependency of the Podkop package
(read from the kit's package metadata), so it is on every BERYL with Podkop; no router script of ours uses it yet.
TOML was considered: best for hand editing (comments), but no stock tool on the router parses it and whether a feed
package exists is UNVERIFIED; it would need the Mac for every switch. UCI as the store was rejected: every Podkop
section is live, so stored profiles would route traffic and show in LuCI. An optional commented source on the Mac,
compiled to this JSON by a tested Python tool, can come later.

Shape (labels only; where links live is decision 1):

```json
{
  "version": 1,
  "providers": {
    "own":     { "kind": "static" },
    "duality": { "kind": "subscription", "fetch": "links" }
  },
  "profiles": {
    "c-vision":   { "provider": "own",     "link": "c-vision",   "enabled": true },
    "dua-a":      { "provider": "duality", "link": "dua-a",      "enabled": true },
    "dua-b":      { "provider": "duality", "link": "dua-b",      "enabled": false },
    "dua-group":  { "provider": "duality", "group": ["dua-a", "dua-b"], "urltest": { "interval": "3m" } }
  },
  "active": "c-vision"
}
```

- **Providers are link sources only**: a subscription (fetched and validated on the Mac, never on the router) or
  static links (our servers). A provider owns no routing and no DNS (the vendor's installer shows what goes wrong).
  Profile names are stable labels given at validation; feed positions are not identities (feed order changes).
- **Selection** = one profile (Podkop url mode: `proxy_string`) or a [URLTest group](GLOSSARY.md#g-urltest)
  (`proxy_config_type=urltest`, `urltest_proxy_links` = its enabled members). Disabled members are left out.
- **One owner per key.** The wrapper writes only the link keys of section `main` (`connection_type`,
  `proxy_config_type`, `proxy_string`, `urltest_*`). Lists and the black list stay with podkop-lists.sh,
  `routing_excluded_ips` with exclude-device.sh, DNS with podkop-set.sh; the wrapper reads them in `--show` and never
  sets `fully_routed_ips` (D-30). Its own state (active profile) lives in its file, not in Podkop's config.
- **Guards** (as in every router script): refuse before storage is ready (L61); refuse while `uci changes podkop` is
  not empty, without printing the changes (L68); never enable, start or restart Podkop while `/etc/mode-switch.paused`
  exists (write the config, report "PAUSED: applies on resume"); never print a link (L35, L75: errors name the key,
  never the value); one evidence log with `Status:`; second run "UNCHANGED".
- Turning the VPN off entirely stays the MODE switch; the wrapper adds no second off switch.

Commands (sketch, router side, started from the Mac by run-on-router.sh):

| Command | Does |
|---|---|
| `--show` | read-only: profiles, enabled, active, what Podkop runs now, whether live UCI still matches the active profile (a stale LuCI page may write old values back, HYPOTHESIS 60%), the pause, lists and exclusions in one line each |
| `--use <profile>` | set the active profile or group, then `--apply` |
| `--enable <profile>`, `--disable <profile>` | include or leave out a profile (in a group or as a choice); the active profile cannot be disabled |
| `--apply` | render the active selection into a minimal `uci batch`, commit only differences, reload or restart unless paused, then podkop-check.sh |

**Switching cost** (none measured on this router; a committed timing script measures them in phase W1):

| Way | What happens | Cost and risk |
|---|---|---|
| `podkop restart` (today's scripts) | stop and start, dnsmasq restarted twice | LAN lookups briefly fail; podkop-set.sh waits 15 s, "may need a minute" (UNVERIFIED) |
| `podkop reload` | sing-box, nft rules and lists rebuilt, dnsmasq untouched | HYPOTHESIS 90%: enough when only links change; includes a blocking time sync and a list download (duration UNVERIFIED) |
| [Clash API](GLOSSARY.md#g-clash) selector | all links in one `selector` section, member chosen at runtime | no restart; but Podkop opens the API on the LAN address :9090 **without a secret** unless YACD is on: any device on the LAN could switch profiles; whether the choice survives a reload is UNVERIFIED (decision 4) |

## Torrents only without the VPN (proposed, D-number on approval)

Today (from Podkop's rules, HYPOTHESIS 85%): with split routing, peers and DHT by address go direct, but tracker
announces, DHT bootstrap names and web seeds under a listed suffix (all `.com`, D-31) go through the VPN and put the
server's address into public swarms; in "everything" mode all torrent traffic goes through it. Podkop 0.7.24 has no
rule by port or protocol. Some hosts forbid torrents (Webdock, FACTS). Proposed layers:

| Layer | Mechanism | Catches | Misses | Test (Docker rig, described) |
|---|---|---|---|---|
| 1 main | the torrent device on `routing_excluded_ips` (exclude-device.sh, exists, tested) | everything from that device, any protocol | torrents on devices that also need the VPN; MAC randomisation; in everything mode its traffic still passes sing-box direct (HYPOTHESIS 75%) | leecher excluded, everything mode: download completes, Xray log empty; control without exclusion shows peers at Xray |
| 2 | known tracker and DHT bootstrap names on the black list (`mac/routes.sh --set direct`, a seed file) | named trackers in both modes | new trackers, raw-address peers in everything mode, web seeds | tracker under a `com`-style white list plus black list: announce direct; control shows it at Xray |
| 3 safety net | our Xray servers: `protocol: bittorrent` to `block` (setup-server.sh version bump, `xray run -test`) | plaintext handshake, uTP (Xray's sniffing is "the most basic") | encrypted peers, DHT, HTTP trackers; Duality and other third-party servers | no router layers: plaintext and uTP blocked at Xray; a run with encryption required documents the miss |
| 4 optional | sing-box `protocol: bittorrent` to direct (the engine has the sniffer; UNVERIFIED by a run) | plaintext TCP, uTP (encrypted uTP HYPOTHESIS 80%) | encrypted TCP, DHT (HYPOTHESIS 90%), HTTP trackers; needs a patched Podkop, lost on upgrade (decision 3) | as layer 3 but on the router: sing-box log shows bittorrent to direct |

Common rig: an opentracker container, two torrent clients on a small generated torrent, a local Xray server built
like setup-server.sh (access log on for the test only), a router container with the kit's engine and Podkop's rules
(the container of tools/test/test-router-scripts.sh may host it). Pass: no tracker or peer connection in Xray's log
and the download completes direct. A port-based nft bypass was rejected (misses outgoing TCP, lost on every Podkop
restart). Field check afterwards: a committed read-only script comparing the server's byte counter before and after a
session (design UNVERIFIED).

## Secrets: where links live (decision 1, not decided)

Fact: an applied link lives on the router in `/etc/config/podkop`, root only, and in the LuCI backup.

- **A. File holds labels only.** Links come at each `--use` from the [password manager](GLOSSARY.md#g-pm), pasted
  hidden, validated in the VM, passed on stdin. No secret in any file the agent or git sees (L63, L75). Every switch
  needs the Mac and a paste; no switch on the router alone.
- **B. Links stored on the router** in a root-only file beside the profiles file. Switch by label without the Mac. More
  copies of secrets on a device in Russia; a lost router leaks every profile (L7); backups carry them; the router
  becomes a second secret store beside the password manager.
- **C. Hybrid (today's state).** Only the active set (one profile or one group) on the router, as now; the rest in the
  password manager. Changing provider works as A; failover inside a group is Podkop's URLTest on the router.

## Test plan

1. **OpenWrt container** like `tools/test/test-router-scripts.sh` and `test-duality-config.sh`: real uci and the kit's
   Podkop package, services stubbed so they fail like the real ones (L86). Cases: each command; second run UNCHANGED;
   pending LuCI changes refused; paused (no start, config written); a disabled member left out; a bad file names key and
   line, never a value; no link in any output or log (synthetic `vless://` and `trojan://` links); lists, DNS,
   exclusions and the pause mark untouched.
2. **Lima VM** (arm64, the kit's engine, as duality-validate.sh): the rendered config passes `sing-box check`; URLTest
   picks a working member when one is down; reload vs restart both route; Clash API selector persistence (only if
   decision 4 is yes); torrent layers in the Docker rig.
3. **BERYL-150F only**, after the Duality trial, with the user running each command. BERYL-7C95 stays frozen (D-29).

## Phases

| Phase | What | Done when |
|---|---|---|
| W0 | Duality trial finished (NEXT-STEPS item 1), podkop-check.sh filters Trojan and group links | the trial's own "done when"; a test shows no Trojan link in its output |
| W1 | read-only timing script (reload vs restart, LAN lookups during it) and a stock-package list (`jq`, `jsonfilter`, `ucode` present) | both committed, tested in the container, run once on BERYL-150F, results in FACTS |
| W2 | profiles file schema and a Mac-side checker (Python), example with placeholders | unit tests pass for good and bad files; errors never show values |
| W3 | router wrapper (POSIX sh + jq): `--show`, `--use`, `--enable`, `--disable`, `--apply` | container suite (test plan 1) passes, including a reviewer's read by someone who did not write it (L68) |
| W4 | Mac side: multi-line secret transport in run-on-router.sh; option A/B/C as decided | stub tests: N links pass hidden, masked in the log |
| W5 | Lima end to end: group, failover, chosen switch way | test plan 2 passes |
| W6 | BERYL-150F: install, switch between two profiles and a group, pause and resume, reboot | route-check.sh: listed site through the VPN, unlisted direct, after each switch and after reboot; STATUS, DECISIONS, LESSONS updated |
| T1-T4 | torrent layers as approved, each with its D-number | the layer's Docker test passes; field check script committed |

## Risks

- Two writers of one key (wrapper and podkop-set.sh, or a LuCI page): mitigated by one owner per key, the L68 guard
  and `--show` flagging drift; a LuCI save from a stale page remains possible.
- Restart breaks LAN lookups for seconds; reload may not be enough after some changes (measured in W1).
- A provider feed changes order or content: labels are given at validation, the router changes only on a validated
  difference; an empty or unreadable feed changes nothing.
- Secrets leaking into logs as new link types arrive: every output filter is tested with each scheme.
- Torrent layers 3 and 4 miss encrypted traffic: layer 1 is the main protection, the others reduce leaks only.

## Decisions for the user

1. **Where links live: A, B or C.** Recommendation: C (no new copy of secrets; a group still fails over on the router).
   Default if unanswered: C, which is today's state.
2. **Do torrents run on one dedicated device?** Recommendation: yes (layer 1 covers everything from it). Default:
   no routing change; layers stay proposals.
3. **Is a patched Podkop acceptable (torrent layer 4)?** Recommendation: no (maintenance on every Podkop upgrade, partial
   coverage). Default: no.
4. **Is switching through the Clash API acceptable?** Recommendation: no for now (open to the whole LAN without a
   secret); switch by reload. Default: no.

Approve as a whole, or name parts to change. After approval and the Duality trial, the first actions are W1 and W2.
