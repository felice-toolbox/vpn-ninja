# New VPN server: from order to working VPN

For the user setting up a server alone. Each step: what to run, why, what success and failure look like.
Built from the run on server C (2026-12-02/03); improved after every finding. Takes about 1 hour.

**Where commands run:** Terminal on the computer, in the [repository folder](GLOSSARY.md#g-repo). Every script writes a log to
[`.private/work/logs/`](GLOSSARY.md#g-evidence) and prints its path: send that path to [the agent](GLOSSARY.md#g-agent) after each step; it reads the log,
records the result and commits. `.private/work/` stays writable, so nothing needs unlocking: the new
server's key goes into `.private/work/known_hosts` at the first connection. After the agent has committed the redacted
copies, seal the raw logs: `bash tools/private-lock.sh seal work/logs/<folder>`.

**Never** paste passwords or [`vless://` links](GLOSSARY.md#g-links) into a chat, a file or a command line.

Terms in links are defined in the shared [glossary](GLOSSARY.md).

Quick check at any time, before ordering, after setup or when a server goes quiet: the [Server smoke test](src/pages/server-smoke.html) (three read-only checks, about 5 minutes).

## Before you order: rules from server C's block (2026-12-10)

Server C worked for about five days of heavy use, then its address went dark on several Russian providers at once,
while C itself and its neighbours at the same hoster stayed fine ([LESSONS](LESSONS.md) L80-L84, STATUS "Server C").
Nothing here prevents a block with certainty (what triggers one is unknown); these rules make a block cheap.

1. **Never one server.** At least two servers at different hosters (not a spare address in the same range), and the
   routers switch between them by themselves (Podkop URLTest). Plus one entry that is hard to block by address (a web
   host's or CDN's shared front, such as `server/user-xray.sh`).
2. **Know what a new address costs before you buy.** At Time4VPS it is about half a month's price. Prefer a hoster
   where a new address is cheap or a new server is billed by the hour.
3. **Clients use a name, not an address.** *Not used: the user decided against a domain (D-34, 2026-12-22); a blocked address is replaced by a new instance and the routers get the new address with `router/podkop-host.sh --replace <NEW_IP>`.* Links point to a DNS name you control; a new address is then one DNS change,
   not new links on every device. (BUILD: `setup-server.sh` still writes the address into the links.)
4. **Split routing on the routers ([D-30](DECISIONS.md)); Russian services never through the VPN.** Only what needs the
   VPN goes through it. Russian apps and sites (banks, marketplaces, government services) are reported to pass the VPN
   addresses they see on for blocking (FACTS): on the phone and the computer, too, keep them off the VPN (the client's
   split rules, the browser version, or a separate device).
5. **Look like an ordinary site** (unproven; from public reports): a real web server behind the Reality fallback, a
   real certificate on your own domain, no borrowed Microsoft, Apple or Google names; SSH not open to everyone on 22.
6. **Check reachability from Russia every day** (step 16), so a block is found in hours, not by a user who lost the
   connection.

**Diagnosing a dark server: rules that cost hours on 2026-12-10.**
- Never measure through a tunnel. A VPN app accepts every connection itself (everything looks "open"), and a router
  with Podkop on sends the computer's traffic through its own tunnel. Quit every VPN app, pause the router's VPN (MODE
  switch), and check that the log's "the address websites see" is the provider's. Only real data counts (an HTTP
  status, a TLS handshake, an SSH greeting), never a bare connection.
- Order: `mac/block-scope.sh` from the Russian line (address, range or network?), `mac/check-server.sh` from abroad
  (is the server up?), `mac/range-scan.sh` from both sides with `--compare` (exactly which addresses are dark), then
  `server/syn-watch.sh --start` (from abroad), `mac/path-compare.sh` (from the Russian line), `syn-watch.sh --report`
  (where the packets die). Commands in step 16.
- Say only what the logs prove: "unreachable from this line", not "the provider blocks it"; a statement from the user
  is marked as such, not written down as measured.

## 0. Once per Terminal window

```
cd ~/FT/project/public/vpn-ninja    # the repository folder
source .private/work/paths.env
export VPN_NAME=B VPN_IP=203.0.113.10
ssh-add --apple-use-keychain "$VPN_KEY"
```

Every script takes its values as parameters (`--name`, `--ip`, `--key`, ...); missing ones are asked one by one
before anything runs, and each script first prints one line with every value it will use. The first two lines set
them for this window: `.private/work/paths.env` holds the paths (SSH key, known hosts, log folder, programs; created once
from `tools/templates/paths.env.example`), `VPN_NAME`/`VPN_IP` name the server (from the hoster panel). The last line
loads the [SSH key](GLOSSARY.md#g-key) once (asks for its passphrase only the first time; the Keychain keeps it).

- Success: `Identity added: ...vpn_servers`.
- Failure: "Bad passphrase": take it from the [password manager](GLOSSARY.md#g-pm). "No such file": create
  `.private/work/paths.env` with `cp tools/templates/paths.env.example .private/work/paths.env`.

## 1. Install the OS ([hoster panel](GLOSSARY.md#g-panel))

Choose **Ubuntu 24.04 (64-bit)**, plain image: no web server, no control panel. Leave **"Run Init Script" unticked**.
Copy the **root password** the panel shows into the password manager, and note the IPv4 and hostname.

The scripts are tested on plain Ubuntu 24.04; a panel or web server would take port 443, which the VPN needs.

- Success: the panel says the install finished (about 3 minutes on Time4VPS).

## 2. Register the server (you, with the agent's lines)

Tell the agent: "new server `<N>`, IP, hostname". It drafts the lines for [`.private/`](GLOSSARY.md#g-private)`sealed/servers.md`
and `.private/sealed/redact-map.tsv` (it writes nothing in `.private/` itself), so logs about the server never reach git
with the real address. Add them one file at a time: `bash tools/private-lock.sh edit sealed/servers.md`
(the file stays writable until you press Enter in that Terminal, then it is locked again), the same for `sealed/redact-map.tsv`.

- Success: the agent confirms that a test line redacts to `<SERVER_<N>_IP>`.

## 3. Put the SSH key on the server

```
ssh-copy-id -i "$VPN_KEY.pub" -o UserKnownHostsFile="$VPN_KNOWN_HOSTS" -o StrictHostKeyChecking=accept-new root@$VPN_IP
```

Asks for the **root password** once (from step 1) and copies only the public key to the server. It also records the
server's fingerprint in [`.private/work/known_hosts`](GLOSSARY.md#g-known), so a later impostor would be refused.

- Success: `Number of key(s) added: 1`.
- Failure: `REMOTE HOST IDENTIFICATION HAS CHANGED` (the OS was reinstalled): run
  `ssh-keygen -R $VPN_IP -f "$VPN_KNOWN_HOSTS"`, then repeat. `Permission denied`: wrong password, copy it again from the panel.

## 4. Replace the root password

```
ssh -t -i "$VPN_KEY" -o UserKnownHostsFile="$VPN_KNOWN_HOSTS" root@$VPN_IP passwd
```

Type a new long random password from the password manager twice (nothing shows while typing); save it as this
server's [**console password**](GLOSSARY.md#g-console). The panel's password may sit in an email; the new one is only for the hoster's
emergency console, because step 7 turns password login over SSH off.

- Success: `passwd: password updated successfully`.

## 5. Prove both logins work

```
bash mac/login-test.sh --password on
```

Checks that the key logs in without questions, then asks for the **new** root password once and logs in with it,
with the key and every other way in removed. It is the last chance to prove the password while SSH still accepts it.

- Success: `PASS key login` and `PASS password login works`.
- Failure: `FAIL key login`: repeat step 3. `FAIL password login`: repeat step 4.

## 6. First check (untouched system)

```
bash mac/check-server.sh
```

Tests ports 22, 443 and 8443 from your network and takes a read-only health snapshot: the "before" picture.

- Success: `Status: OK: ports open 1/3` (only SSH), and several warnings: baseline not applied, password login on,
  no firewall, no fail2ban, journal without a cap. Step 7 fixes all of them.
- Failure: `health check failed (exit 255)`: SSH failed, see step 0 and step 3.

## 7. Baseline: updates and security

```
bash mac/run-on-server.sh --script server/harden-server.sh
```

Installs all updates and sets up what keeps the server safe without attention: key-only SSH, firewall (SSH only
for now), fail2ban, automatic security updates with a nightly reboot when needed, journal size cap, swap,
traffic statistics. It asks before each risky change: **answer `y`** each time (an unclear answer is asked again).

- Success: `Status: COMPLETED (warnings: 0)`, then a reboot in 1 minute; SSH is back after about 2 minutes.
  A fresh image installs a few hundred updates (C: 342, about 5 minutes; quiet periods are normal).
- Failure: `ERROR: ...` with the last lines of the package log: send the log path. Running it again is safe.

## 8. Prove password login is off

Wait 2 minutes after step 7, then:

```
bash mac/login-test.sh --password off
```

Asks the server which login methods it offers, without typing anything.

- Success: `PASS key login` and `PASS password login is off (server offers only: publickey)`.
- Failure: `password login is still offered`: send the log; do not continue.

## 9. Check after the reboot

```
bash mac/check-server.sh
```

- Success: `Status: OK: ports open 1/3, health snapshot taken, server warnings: 0`; the new kernel is running.

## 10. Phase 2a (optional): is the address usable from Russia?

Do it for a server at a **new hoster** (it found throttled addresses before); skip it for a second server at a
hoster whose address already passed (C was skipped: A at the same hoster passed). It needs a [Russian-PC](GLOSSARY.md#g-rupc) session.

```
bash mac/run-on-server.sh --script server/test-web-start.sh
```

Starts a temporary web server with an 8 MB file and opens ports 80 and 443. Then the agent builds the Russian-PC
package (`windows/phase2a-...`); run it there and send back its evidence file. Afterwards:

```
bash mac/run-on-server.sh --script server/test-web-stop.sh
```

- Success: start prints `TEST SERVER RUNNING`; the Russian PC reports `PASS`; stop prints `TEST SERVER STOPPED`
  and closes exactly the ports the start opened.
- Failure: the Russian PC reports `FROZEN` or `BLOCKED`: the address is unusable; ask the hoster for another
  address or a refund (within its refund period).

## 11. Install the VPN (Xray)

```
bash mac/run-on-server.sh --script server/setup-server.sh
```

Installs Xray with two entry points (Vision on 443, XHTTP on 8443), picks a [camouflage site](GLOSSARY.md#g-camo) among the server's
neighbours (about 1 minute), opens both ports and checks that Xray itself serves them. The links are written to
the server only, never printed.

- Success: `Xray itself listens on 443 (Vision) and 8443 (XHTTP)` and `Client links written to /root/vpn-links.txt`.
  New names (the camouflage site) appear: the agent adds them to the private map before committing.
- Failure: `port 443 is held by '...'`: run the stop command from step 10. No camouflage site found: the agent
  gives the command again with `--fallback-sni` and a chosen site.

## 12. Save the links

```
ssh -t -i "$VPN_KEY" -o UserKnownHostsFile="$VPN_KNOWN_HOSTS" root@$VPN_IP cat /root/vpn-links.txt
```

Shows the two `vless://` lines on screen only (this session is not logged). Copy each into the password manager
under this server: Vision (443) is the main one, XHTTP (8443) the backup.

**Keep the setup for a new address (D-34).** A blocked address is replaced by a new instance with the same keys and
IDs, so keep a copy of the server's Xray configuration now: show it the same way
(`cat /usr/local/etc/xray/config.json` instead of the links file) and store it in the password manager as a secure
note, or use the hoster's snapshot if it keeps one. A fresh `setup-server.sh` run on a new instance makes new keys and
IDs, which means new links on every device. On the new instance, put that file back before Xray starts; then on each
router only the address changes:
`bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-host.sh -- --replace <NEW_IP>` (it finds the old address itself; with two server addresses in use it asks for `--from <OLD_IP>`)
(phone and computer clients: edit the address in the link by hand). If the camouflage site was a neighbour in the
old address range, check it from the new address first (`server/reality-check.sh`; HYPOTHESIS 70% it needs
`server/change-camouflage.sh`, which changes the links' camouflage name).

## 13. Final check

```
bash mac/check-server.sh
```

- Success: `Status: OK: ports open 3/3, health snapshot taken, server warnings: 0`.

## 14. Load test (optional)

```
bash mac/load-test.sh --bytes 1G --direct
```

Downloads 1 GB through the server from a container with the router's system, then the same without the VPN to
compare. Needs Docker running. More options and examples: [BANDWIDTH-TESTS.md](BANDWIDTH-TESTS.md).

- Success: `Status: PASS: 1G through the VPN (xray), all requests succeeded`, the exit address is the server's.
- Failure: `no connection through the server`: send the log.

## 15. Next day

```
bash mac/check-server.sh
```

- Success: `Last install run` shows a result from that morning, `Pending (full upgrade): 0 packages`, warnings 0.
  A warning `Xray ... installed, ... released` only means a newer Xray exists; the agent decides about updating.

## 16. Every day, and when the server goes dark

**Every day, from the Russian line** (every VPN app quit, the router's VPN paused), about 1 minute:
```
bash mac/block-scope.sh "$VPN_IP" --log-dir .private/work/logs/<name>
```
Expected `SERVER ANSWERS`. `ADDRESS ONLY` on a server that works from abroad means its address is blocked from Russia:
switch the routers to the other server, then follow the diagnosis below and order a new address.

**When it goes dark** (the order from "Before you order"; the Lithuanian or any foreign VPN on only where marked):
1. VPN on: `bash mac/check-server.sh --name <name> --ip "$VPN_IP" --log-dir .private/work/logs/<name>`: is it up?
2. VPN off, then on: `bash mac/range-scan.sh "$VPN_IP" --log-dir .private/work/logs/<name>` once each way; the second
   run adds `--compare <the first log>`.
3. VPN on: `bash mac/run-on-server.sh --name <name> --ip "$VPN_IP" --script server/syn-watch.sh --log-dir .private/work/logs/<name> -- --start --minutes 10`
4. VPN off, within those 10 minutes: `bash mac/path-compare.sh "$VPN_IP" --ref <a neighbour that answers> --registry --log-dir .private/work/logs/<name>`
5. VPN on: the command of 3 with `-- --report --src <the address step 4 says websites see>`.

