# CLAUDE.md: vpn-ninja (cold start for any new session)

Reliable internet from Russia for one person, built and proven in gated steps: two VPN servers (Xray VLESS +
Reality), travel routers (GL-MT3000, OpenWrt, Podkop), client apps, and a remote Russian PC used as a probe.
This repository is the whole project: plan, decisions, tested scripts, evidence, lessons. **Build on it; do not
redo finished work or rewrite tested scripts** without a reason, a version bump and a test.

## Start here (in this order)

1. This file.
2. Read `docs/STATUS.md` and the first item in `docs/NEXT-STEPS.md`. **Next session starts with Duality on BERYL-150F (D-32).**
   Follow `docs/src/pages/duality-beryl.html#session` one step at a time. Prepare the private profile transfer before requesting the link. BERYL-7C95 stays frozen.
3. `docs/GLOSSARY.md` (all project terms), `docs/DECISIONS.md` (D-01..D-32, do not reopen without new evidence), `docs/LESSONS.md` (every problem met,
   its fix, the rule it left; read before building anything), `docs/FACTS.md` (dated facts; re-check what matters).
4. `git log --oneline`: one commit per finished phase, newest last.
5. Optional for the human view: `docs/index.html`, the handbook: every HTML document as a tab (Plan, VPN explained,
   Router arrival check, Router setup, Plan v1 history).

Then reply with a 5-line summary of where things stand and the next step with exact commands.

## The user

- Communicates in **English only** (D-15). Confident computer user, not a network specialist: make the technical
  decision yourself, explain briefly why, give exact commands. One question per reply at most.
- Prefers **one step at a time**: give only the commands to run now, say where each runs (Mac `~]`, server
  `root@srvA`, Russian PC), never include trailing stop commands, avoid bare domains inside commands (L18).
- Priority: maximum reliability at balanced cost; robust over quick.
- Currently in Georgia; arrives in Russia around **2026-11-29**. Works remotely for an employer and needs the
  employer's GlobalProtect and AWS Client VPN on a work laptop. Employer approval (gate 0.1) is the user's to obtain;
  never design anything to hide the work location from the employer.

## Privacy (the repository may be published)

- **Never commit** real addresses, hostnames, the camouflage site, employer hosts, names, the probe PC's location,
  client IDs, keys or links. Committed files use placeholders: `<SERVER_A_IP>`, `<SERVER_A_HOST>`, `srvA`,
  `<CAMOUFLAGE_A>`, `<EMPLOYER_GP_PORTAL>`, `<RU-PC town>`, `the employer`, `the user`, ...
- Real values live in **`.private/`** (git-ignored): two folders: **`sealed/`** (locked: `secrets/`, `servers.md` (what each
  placeholder means), `redact-map.tsv` (rules), `evidence-raw/`, `billing/`, `archive/` (two early snapshot zips)) and
  **`work/`** (writable: `downloads/`, `logs/` (every script's log folder), `known_hosts`, `paths.env`). Read them when you need
  a real value for a command you give the user; never copy them into a tracked file or a commit message.
  What each path holds, who reads it, and when a file may be deleted: `docs/PRIVATE-FOLDER.md` (files there are
  read-only; delete only content-proven duplicates).
- The **pre-commit hook** (`git config core.hooksPath tools/git-hooks`; check it is set) runs
  `tools/privacy.py scan --staged` and blocks private values, IPv4/IPv6 addresses not in `tools/allowed-ips.txt`,
  MAC addresses (any written form) not in `tools/allowed-macs.txt`, UUIDs, vless links, private keys and binaries.
  Examples in docs and tests use only allowlisted values (documentation ranges, `AA:BB:CC:DD:EE:FF`, `02:00:00:00:..`). Never bypass it (`--no-verify` is denied in `.claude/settings.json`). If it blocks, redact.
- New evidence: scripts write raw logs to `.private/work/logs/` (a file returned from the Russian PC: the user saves it
  there); the agent runs `python3 tools/privacy.py redact .private/work/logs/<f> evidence/<f>`, commits, and then
  the user seals the raw log: `bash tools/private-lock.sh seal work/logs/<f>`. **The agent never
  writes, moves or deletes anything in `.private/`** (user, 2026-12-08): it reads and recommends; the user locks and
  unlocks with `tools/private-lock.sh` (`docs/PRIVATE-FOLDER.md`).
- A new server, domain or person: add a map line to `.private/sealed/redact-map.tsv` **before** committing anything that
  mentions it. New machine setup: `tools/templates/README.md`.
- Secrets (vless links, passwords, private keys) never go into chat, evidence or files: password manager only.
  `.private/sealed/secrets/` is off-limits to the agent.

## Environment and access

- Since 2026-12-01 the agent also runs on a Mac **without GlobalProtect** (user's statement); there the route
  check is informational (`mac/check-server.sh` warns on a tunnel route, does not stop). On the **work Mac**
  (employer-managed, MDM, GlobalProtect) the old rules hold: the user disconnects GP from its menu, never
  disables its extension or enforcement (D-16, L15); check `route -n get <ip>` first (L14); GitHub downloads may
  fail while GP is on (L16).
- The agent's guard **forbids remote shells**: the user runs every server command; you give them one at a time.
  The SSH key lives in **`.private/sealed/secrets/vpn_servers`** (passphrase; `ssh-add --apple-use-keychain
  .private/sealed/secrets/vpn_servers`), known hosts in `.private/work/known_hosts`. Never copy or link keys into HOME;
  the agent passes the path but never reads, prints or copies the files in `.private/sealed/secrets/`.
- The Russian PC is reached by the user over Remote Desktop only (short sessions; no admin; never a full-tunnel
  VPN there, it cuts Remote Desktop: local SOCKS proxy mode only).
- Writes inside this repository are allowed; old paths on `/Volumes/...` are archived in `.private/sealed/archive/`.

## Working conventions

1. **Evidence rule**: every script writes exactly one evidence file (Windows `evidence\EVIDENCE-<phase>-<script>-<time>.txt`,
   server `/root/EVIDENCE-<phase>-...txt`), also on failure or Ctrl+C; header with script+version, run ID, machine
   hash, times, status, parameters; secrets masked.
2. **Windows scripts**: PowerShell 5.1 compatible, ASCII, CRLF, no admin, `curl.exe`, a double-click `.cmd`, a README
   (Russian `README-RU.txt` for whoever sits at the PC). Packages live in `windows/phaseX-READY-NOT-RUN/`; rename to
   `-EXECUTED` once evidence is in; never edit an executed package (`windows/MANIFEST.md`). Build zips with
   `tools/build-ru-probe.sh <folder>` (bundles pinned, checksum-verified Xray; zips and binaries are never committed).
3. **Server scripts**: bash, idempotent, verify the effective state (not the written config), validate Xray configs
   with `xray run -test`, keep a rollback, write evidence. Never `FORCE=1` setup to change keys: use
   `server/rotate-keys.sh`. Testers get their own client IDs (D-19).
4. **Test before shipping**: `bash -n` + shellcheck; PowerShell parsed with pwsh; end to end in Docker against a real
   Xray server, including crash/restart, second start, stop and outage (recipe and pitfalls: LESSONS L19-L22).
   Server scripts: `tools/test/test-server-scripts.sh` (systemd Ubuntu container); Mac scripts:
   `tools/test/test-check-server.sh`, `tools/test/test-run-on-server.sh` (stubs). Say plainly what could not be tested.
5. **Record progress** after each result: `docs/STATUS.md`, `docs/DECISIONS.md` (new D-number), `docs/LESSONS.md`
   (new L-number for every problem met), then rebuild the handbook: `python3 docs/src/build_docs.py` (add or update
   the step in the `STEPS` list of `docs/src/gen_guide.py`, which also drives the Map tab's journey and its YOU ARE HERE (the first
   `next` step; a new stage needs its phase and lane in `PHASE_LANE`); device states and situations live in `docs/src/gen_map.py`; hand-written pages are `docs/src/pages/*.html`; never edit
   `docs/index.html`). Each topic lives in one page: link to it (`router-setup.html#flash` becomes a tab link) instead
   of repeating it. Bump script versions with a reason.
   In user-facing docs, link the **first mention** of each entity (a file, key, term) to its entry in the shared glossary
   `docs/GLOSSARY.md` (add the term there if missing), or to the page that defines or creates it (user, 2026-12-03).
6. **Parameters** (user, 2026-12-05): every script takes all inputs as parameters (flags, also positional where
   documented) via `lib/params.sh`: missing required values are asked one by one before anything runs (exit 2 without
   a terminal), `VPN_<FLAG>` environment variables also supply them (`source .private/work/paths.env`, template in
   `tools/templates/paths.env.example`), and the script prints one line with every parameter as used. No script
   reads `.private/` by default; outputs go to stdout or to a path given as a parameter (`--log-dir`, `--out`).
7. **Checks only through committed scripts** (user, 2026-12-05): the agent runs no ad-hoc probes (no inline curl, dig,
   route, ps or server commands to find something out). Every check is a script in this repository, consistent with the
   others (`lib/params.sh`, one evidence log with the shared header and a `Status:` line, read-only unless it says so,
   generic: nothing instance-specific built in), tested and committed first; the user runs it and shares the log path.
   Running the repository's own tests is fine.
8. **Git**: commit finished, tested steps with explicit paths (never `add -A`/`.`), the repository's own identity,
   no attribution trailers, never amend, never push (report branch and sha; the user pushes). One phase or logical
   change per commit; the body says why. **`dev` stays linear** (user, 2026-12-08): a work branch comes in by
   `git merge --squash` and one commit, never a merge commit. **Commit as you go** (user, 2026-12-02): commit each finished, tested step
   at once without asking; never let a large uncommitted pile build up.

9. **Network diagnosis** (L80-L84, 2026-12-10): never conclude through a tunnel (a VPN app on the computer, or a router
   with Podkop on: the gateway is the router); count only real data (HTTP status, TLS handshake, SSH greeting); check a
   tool runs as the user before reading its silence; write the weakest claim the log proves and mark the user's
   statements as theirs. Routing, protocol or default changes on the routers are decisions: ask, then record a D-number.
10. **Servers** (L82, NEW-SERVER "Before you order"): never one server or one address; links to a name; split routing
   (D-30); a daily reachability check from Russia.

## Hard don'ts

- Do not regenerate keys unless asked; do not change the SSH port or re-enable password login; no public admin panels.
- Do not recommend routers other than GL-MT3000 (D-06), Russian-owned hosters, big clouds (AWS, Hetzner,
  DigitalOcean, OVH, Linode/Akamai, Scaleway, Oracle) for VPN servers, or FirstVDS.
- No heavy scans from servers (abuse flags). No AmneziaWG 2.0 or older on anything new; routers use VLESS.

## Folder map

- `docs/`: STATUS, NEXT-STEPS, DECISIONS, LESSONS, FACTS; `NEW-SERVER.md` (the runbook for a new server: quote its
  steps to the user, improve it after every finding); `src/pages/server-smoke.html` (the Server smoke test tab: is a server usable from here now, three read-only checks in 5 minutes); `BERYL-150F-RUN.md` (the second router: every procedure in order with what each must say); `DLINK-TW11-RUN.md` (a D-Link DIR-825 rev. I1: findings, inspection, backup, update plan); `PLAN-FALLBACK-ROUTES.md` (2026-12-11 plan, two tracks: split routing on BERYL-150F, the alwaysdata fallback with a switch; approval first); `PLAN-BERYL-WRAPPER.md` (2026-12-21 plan, after the Duality trial: one profiles file to switch providers and profiles on the BERYL routers, torrents direct; approval first); `ROUTES.md` (split routing: check sites from the provider's line, compare, push to Podkop; AWS and the work laptop); `EMERGENCY-ALWAYSDATA.md` (an emergency VLESS entry behind alwaysdata's HTTPS, from scratch; breaks their rules: the warning with the exact texts comes first); `RU-PC-RUN.md` (the Russian-PC session for server C: build, steps, what to collect); `BANDWIDTH-TESTS.md` (optional load and speed tests); `MACOS-VPN-SETTINGS.md` (Mac DNS and client settings, with and without the router); `FIELD-CHECK.md` (step-by-step check of every link on a Mac on plain Wi-Fi, logs into one folder); `COOKBOOK.md` (one-line recipes for maintenance: passwords, keys, links, camouflage, checks); `SPEED.md` (every network mode measured the same way, BERYL on the provider's line, tuning, cleanup); `CAMOUFLAGE.md` (how Reality depends on the camouflage site, the server C incident, mitigation and detection); `V2RAYN-MACOS.md` (VPN client on a personal Mac);
  `ETHERNET-ADAPTERS.md`; `index.html` (the handbook, built by `docs/src/build_docs.py`
  from `docs/src/gen_guide.py`, `docs/src/pages/*.html` and `docs/src/fonts.css`); `history/` (old snapshots).
- `guide/`: the generic, reusable handbook (`pages/*.md`, built into `index.html` by `guide/src/build_guide.py`; checked by `tools/guide-lint.py` with `tools/guide-denylist.txt`; tested by `tools/test/test-guide.sh`).
- `server/`: `harden-server.sh` v1.2 (OS baseline, first), `setup-server.sh` v1.5 (Xray; needs the baseline),
  `rotate-keys.sh` v1.1, `health-check.sh` v1.4 (read-only health, usage, security), `reality-check.sh` v1.1 (read-only: does each port pass a TLS visit on to its camouflage site, and why not), `change-camouflage.sh` v1.1 (new camouflage site, keys and IDs kept, rollback), `find-camouflage.sh` v1.0 (read-only: ranked camouflage candidates in the server's /24, self-steal-like first), `journal-report.sh` v1.2 (read-only:
  journal per day and source, what a cleanup frees, a sieved timeline), `xray-access-log-off.sh` (for servers set up before v1.5), `syn-watch.sh` v1.1 (do connection attempts from a network reach the server and get answered: `--start` a background capture, `--report --src`; tested by `tools/test/test-syn-watch.sh` in Docker), `user-xray.sh` v1.3 (Xray as an ordinary user on a managed web host such as alwaysdata: VLESS over XHTTP or WebSocket behind the host's HTTPS; no root; the site runs `~/xray/run.sh`, off by a flag file (404); tested by `tools/test/test-user-xray.sh` in Docker), `test-web-start.sh`/`test-web-stop.sh` v2.0 (Phase 2a
  test web server, systemd services, firewall undone), SSH fix;
  `EXECUTION-RECORD.md` (what ran on servers A and C). Server scripts take everything instance-specific as options; none
  prints secrets.
- `router/`: scripts that run on the OpenWrt router (POSIX sh, no bash there), started from the Mac with `mac/run-on-router.sh`: `state.sh` (read-only: settings storage ready, unclean start, LAN, address server, root password set), `set-lan.sh` (own LAN address, only when the change will survive), `uplink.sh` (read-only: WAN address, internet beyond the gateway, names, clock), `kit-install.sh` (the offline kit: checksums, install, podkop-engine version proven; copied and started by `mac/router-kit-install.sh`), `podkop-check.sh` (Podkop's global check summarised), `podkop-set.sh` v1.1 (Podkop through one link: a Vision link (fp=firefox) or, since v1.1, a TLS link with XHTTP or WebSocket behind a web host's front; the link on input, hidden, checked; keeps split routing set by podkop-lists.sh (`--routing everything` to undo); idempotent; ends with the global check; `# Needs:` copies podkop-check.sh along), `perf.sh` (read-only: what limits speed: processor, engine, channel load, links), `snapshot.sh` (read-only: storage and memory now, anomalies with thresholds, what could be cleaned), `mode-switch.sh` (optional: the side MODE switch as a VPN pause, learnt first), `button-probe.sh` (read-only: does the MODE switch reach the system: its description, the pin and the events in a watch window), `cleanup.sh` (setup leftovers; dry run by default; `--configs` also removes package defaults left beside your configs, *.apk-new), `wan-mac.sh` v2.0 (show, set (any written form), --factory, --restore [N] of the WAN MAC; every change records the address in use in /etc/wan-mac.backup, 10 lines; --show also the built-in address from the factory data; `--install` keeps it on the router as `wan-mac`, step tools of the guided setup), `join-wifi.sh` (internet from another Wi-Fi: --scan, --join with the password hidden, --status listing every client entry, --repair keeping one, --forget), `exclude-device.sh` (a whole device always direct: a fixed address on the address server plus Podkop's `routing_excluded_ips`; `--show` the devices, `--add`, `--remove`; for the work laptop, plan R5; tested by `tools/test/test-exclude-device.sh`), `podkop-host.sh` v1.1 (the server address inside Podkop's links: `--show` scheme, address, port only; `--replace NEW` finds the one IPv4 address in use (two or more: refuses, `--from OLD` names one) and changes only the address after @ in its links, lists kept in order, one restart, not while paused; for a new instance after a block, D-34; tested by `tools/test/test-podkop-host.sh`), `podkop-lists.sh` v1.3 (`--all-except "ru …"`: the whole LAN into the VPN but the given endings, D-38; Podkop's VPN list: `--show` read-only with the MODE pause; `--apply` split routing with given domains, a black list (`--direct-domains`, Podkop's exclusion section, D-31) and Podkop's `youtube` list, restart only on change; tested by `tools/test/test-podkop-lists.sh`), `wifi.sh` (--check read-only; --apply: country, channels, WORK or --ssid NAME with WPA2/WPA3, key asked hidden; --width 80|160 for the 5 GHz radio; --set-width 80|160 changes only that width, no key asked). Tested by `tools/test/test-router-scripts.sh` in an OpenWrt container.
- `windows/`: Russian-PC packages (redacted copies) and `MANIFEST.md`.
- `probe/`: the one field probe for every OS (D-26): `probe.py` (entry point: check, then a menu of stages), `probe_lib/`, `packages/<package>/` (`probe.ini` template with placeholders, test plan), launchers; bundle built by `python3 tools/build-probe.py <package> --os win|mac|linux [--arch both|arm64|x64]` into `dist/probe-<package>-<os>[-<arch>]-ru.zip`; tested by `python3 -m unittest` in `probe/` and `tools/test/test-probe-py.sh`.
- `macos-probe/`: the same tests as a macOS package for a Mac in Russia (`.command` files, no admin) and `MANIFEST.md`;
  zip built by `tools/build-mac-probe.sh`, tested end to end by `tools/test/test-mac-probe-package.sh`.
- `evidence/`: returned evidence (redacted). `mac/`: `login-test.sh` (key login works; password login on/off as
  expected), `load-test.sh` (traffic through a server from a router-like client), `vless-to-singbox.sh` (links in, safe sing-box TUN config
  config.json out, via podkop-engine's decode-link), `test-singbox-config.sh` (each outbound of a config tested), `speed-test.sh`, `speed-compare.sh`, `speed-series.sh` (the same measurements in any mode; one table and a summary CSV for charts; all modes guided in one sitting, the root password asked once), `router-guide.sh` (the whole router setup, guided: prepare, act, check, expected, if unexpected per step; --list, --from; one SSH connection per router address for the run, so the root password is asked once; optional steps mode, final and wifi160), `router-reach.sh` (can the Mac reach the router over the cable, and why not), `device-snapshot.sh` (read-only: a full copy of a Linux-based device's flash partitions and live files over SSH, for history and a later comparison with a standard firmware; tested by `tools/test/test-device-snapshot.sh`), `device-services.sh` (read-only: running programs and listening ports of a Linux-based device over SSH, with `--expect-stopped` and `--expect-closed` verdicts; tested by `tools/test/test-device-services.sh`), `routes.sh` (split routing state: `--check` sites into `.private/work/routes.tsv`, `--compare` and `--push` with the router via `router/podkop-lists.sh`; seed list `mac/routes-seed.txt`; tested by `tools/test/test-routes.sh`), `route-check.sh` (behind the router with split routing on: the router answers this computer's lookups (Podkop's fake range), a Russian marker direct, a listed marker into the VPN; read-only; tested by `tools/test/test-route-check.sh`), `alw-switch.sh` (the alwaysdata fallback's switch: `on`, `off`, `status` over one SSH session, like the MODE switch; tested by `tools/test/test-alw-switch.sh`), `alw-guide.sh` (the emergency alwaysdata entry guided: upload, port, install, site, link, test; `--off` removes it; tested by `tools/test/test-alw-guide.sh`), `camouflage-candidates.sh` (read-only: candidate camouflage sites ranked without scanning anyone: TLS 1.3 with HTTP/2 as setup-server.sh tests it, and whether they are hosted in the server's AWS region by AWS's published ranges; `--sites` or `--sites-file`; for AWS servers, D-35; tested by `tools/test/test-camouflage-candidates.sh`), `remote-access-check.sh` (read-only inventory of what could let someone reach or watch this Mac: sharing, remote-access tools, ports, background items, privacy permissions, profiles, extensions, VPNs, certificates, programs; its log stays out of the repository; tested by `tools/test/test-remote-access-check.sh`), `block-scope.sh` (a server silent from here: its address, its /24, its /16 or this network; read-only), `range-scan.sh` (which addresses of a /24 really answer from here, real data only so a VPN app cannot fake it; `--compare` with a run from another network; read-only), `path-compare.sh` (TCP traceroute to a silent server and to a neighbour that answers: the hop where packets die; `--registry` searches Russia's published blocklist locally; read-only), `router-vpn-check.sh` (behind the router, no client: exit address, DNS, a site, speed), `router-kit-install.sh`, `run-on-router.sh` (router scripts from the Mac; `VPN_SSH_CONTROL_DIR` reuses the caller's connection, `mac/lib-router-ssh.sh`), `clean-state.sh` (after quitting VPN clients: leftover processes, tunnels, routes, proxy; the direct path), `watch-vpn.sh` (a sample every 10 s: exit, local port, server relays outside the tunnel, client restarts), `field-baseline.sh`, `field-client-check.sh` (FIELD-CHECK steps 1 and 4-6: network without VPN, then a verdict per connected client; macOS bash 3.2), `proxy-state.sh` (read-only: system proxy,
  running VPN cores, TUN routes, the address websites see), `diagnose-links.sh`
  (every link of a file diagnosed from the Mac's network: TCP, TLS via the address, tunnels per client and
  fingerprint, `--services` list; macOS bash 3.2, no Docker), `smoke-links.sh` (under 2 minutes: is the full test
  worth running), `sites-check.sh` (which sites this network reaches now, a list in parallel; the reachable download files as `--url` for speed-test.sh; list `mac/sites-default.txt`), `link-monitor.sh` (every link every 2.5 min until stopped, one instance, keeps the Mac awake),
  `probe-summary.sh` (one line per kit test), `lib-links.sh` (shared link parsing and client configs), `run-on-server.sh` (run any `server/*.sh` on a server by
  name and IP, interactive, one log), `check-server.sh` v1.3 (route, ports, health), `lib-ssh-session.sh` (one SSH connection per host for the terminal session: the password or passphrase asked once, reused by every script for 30 minutes; not for login tests), `lib-ssh.sh` (shared SSH
  settings), `commands.md` (Mac-side commands).
- `aws/`: `aws-server.sh` v1.4 (VPN server instances on AWS EC2 with the plain AWS CLI, server D, D-35: a menu or `--action create|start|stop|status|allow|ports|delete|erase-all|list` (`allow` only adds; `ports --ip A --ports "22 443"` gives one address exactly those ports, removing its other rules after confirmation); AWS sees only neutral names: every resource tagged `nin=nin-<number>` (the instance's number, kept in its folder's `state.env`), named `nin-<number>-<role>`, no project, server or purpose name anywhere; `list` shows them all with their real state in AWS (a tag whose resource is gone: `not found (tag only)`); `create` uses a declarative spec from `aws/specs/<spec>.json` chosen from the list or `--spec`, checked by `aws/spec.py` (unknown keys and wrong types refused; one spec now: `stockholm-t3micro`, Stockholm, t3.micro amd64, Ubuntu 24.04, 10 GiB gp3); own network, SSH and the VPN ports only from listed addresses (create and allow only add, never remove: L93; the ids of the rules made are recorded in state.env RULES=); its own SSH key made in its folder, encrypted with a random passphrase kept in the macOS Keychain and, for recovery, in the folder (D-36; root login, an `ssh_config` kept on the current address), the disk encrypted and read back, `events.log` and `STATUS=` mark its life, `delete`/`erase-all` remove the key in AWS and on disk; a new public address on every start; `erase-all` removes everything with a `nin` tag after typing ERASE; steps in `aws-server-steps.sh`, shared parts in `lib-aws.sh`), keys in `aws/aws.env` (template `aws.env.example`), one git-ignored folder per instance in `aws/instances/server-<name>/`: `ssh_config`, `keys/` (key, passphrase, known_hosts), `state/` (state.env, events.log, addresses.log), `logs/` (every evidence log; a flat folder from 1.0 is moved in by the next action); tested by `tools/test/test-aws-server.sh` with a fake AWS CLI (`tools/test/aws-stub.sh`).
- `lib/params.sh`: parameters for every bash script (declare, parse, ask, summary line; tested by
  `tools/test/test-params.sh`).
- `tools/`: `fetch-router-kit.sh` (offline router package kit, proven offline in Docker), `privacy.py` (redact/scan), `git-hooks/pre-commit`, `build-ru-probe.sh`, `build-mac-probe.sh`, `build-probe.py`, `private-lock.sh` (the private folder's sealed/work layout: status, lock, unlock, edit, seal, migrate), `allowed-ips.txt`, `allowed-macs.txt`, `test/`,
  `templates/` (machine-local file templates with setup steps).
- `.claude/settings.json`: shared permissions (denies push, broad adds, unverified commits).
- `.private/` (not in git): `sealed/` (locked: real values, raw evidence, archive, the SSH key) and `work/` (writable:
  `downloads/` with verified program releases, used first by the builders and tests so they work while GitHub is
  unreachable; `logs/`; `known_hosts`; `paths.env`). Layout and locks: `tools/private-lock.sh`.
