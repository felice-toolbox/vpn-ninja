# FACTS (researched 2026-11-05 to 2026-11-12; re-check anything that matters, things change weekly)

Terms: [glossary](GLOSSARY.md).

## Russian filtering

- Plain WireGuard and OpenVPN blocked since February 2026; 469 VPN services blocked (SecurityLab).
- TSPU lets a connection start, judges behaviour after ~16 KB, silently stalls or resets. Since
  August 2026 whole subnets of VPN-popular hosters are blocked. Uneven by ISP and region.
  (Teplitsa analysis: https://te-st.org/2026/09/30/vlessmore/)
- Data-center networks inside Russia are filtered less than home ISPs (why RU-PC on an office ISP is a
  better probe than a Russian VPS).
- Big clouds often throttled or blocked from Russia: on RU-PC, Hetzner/OVH/Linode fully blocked; AWS
  and Cloudflare were fine on this ISP.
- Mobile internet "whitelist mode" in many regions: only allowlisted IPs reachable; no tunnel helps.
- Many Russian apps detect an active VPN: split tunnelling for Russian services is required.
- A SIM arriving from abroad may get no mobile data/SMS for up to 24 h (captcha link can lift it).
- Legal (not legal advice): no fine for merely using a VPN; fines for advertising VPNs, for
  knowingly searching extremist materials (KoAP 13.53, 3-5k RUB); VPN use is an aggravating
  circumstance in crimes; VPN *service owners* must connect to RKN's system (fines up to 8 mln RUB),
  so keep friends' access small, temporary, free.
- Since 2026 Russian hosting providers may not host VPN infrastructure (anti-fraud package); a further
  ban from 2028-03-01 is proposed.

## Protocols and software

- REALITY server (https://github.com/XTLS/REALITY, `tls.go`, read 2026-12-05): dials `dest` at the start of
  `Server()` for every incoming connection, before reading or authenticating the ClientHello, and mirrors the client's
  bytes to it; unauthenticated visitors are relayed to the real site; for authenticated clients it reads the shape of
  the site's answer (TLS 1.3, X25519 or X25519MLKEM768, record lengths) and runs its own handshake; no handshake or
  read time limit in `Server()` ("TODO: Probe some time-outs"); a failed dial closes the client connection.
- Xray-core current release seen: 26.10.31. `xray x25519` prints `PrivateKey:` and
  `Password (PublicKey):`. Reality on non-443 ports triggers a warning.
- AmneziaWG 1.5 and 2.0 are vulnerable to blocking; Amnezia recommends 3.1 for self-hosted; 2.0 and 3.1
  share one container (app cannot run both). Routers (Keenetic, OpenWrt, GL.iNet) do not support AWG 3.x.
  (https://docs.amnezia.org/documentation/instructions/new-amneziawg-selfhosted/)
- Podkop: beta, needs OpenWrt 24.10+, URLTest auto-switch across VLESS links. XHTTP support depends
  on the engine and version (see the 2026-12-16 test below). (https://github.com/itdoginfo/podkop; subscription helper:
  https://github.com/Naz1anmak/podkop-urltest-subscription)
- RealiTLScanner authors advise not to scan from cloud servers (flag risk).
- Podkop DNS (podkop.net/docs/dns and /docs/settings, read 2026-12-05): chain "PC - Dnsmasq 0.0.0.0:53 - Sing-box
  127.0.0.42:53 - DNS-server"; DNS Protocol Type DoH, DoT or UDP; for proxy mode it recommends the provider's plain
  DNS or 77.88.8.8/77.88.8.1 and calls foreign DoH/DoT/UDP "unstable recently"; "Don't Touch My DHCP!" (default off)
  stops it from making sing-box the router's resolver. Not stated: whether its DNS leaves through the proxy.
- upstream sing-box has a TUN but no XHTTP; podkop-engine 1.14.6-r30 has XHTTP but no TUN ("tun inbound is not
  included in this build (podkop_slim)", 2026-12-05).
- macOS (measured 2026-12-05, v2rayN 7.25.6 Tun): lookups to a resolver on the local subnet go straight over Wi-Fi,
  around the TUN; lookups to public resolvers enter it. Wi-Fi DNS 1.1.1.1 moved all lookups into the tunnel.

- 2026-12-10: server C's address (Time4VPS) stopped answering on every TCP port and to ping from the user's home
  line in Russia, while other addresses in its /24 and /16 answered and C was up (checked from abroad); other Russian
  providers lost it too (user). Address-level, not protocol-level: port 22 and ping silent as well. The day before,
  C carried 56 GiB. HYPOTHESIS 80%: a national block (TSPU); its trigger is unknown (volume, pattern or reports).
  Range scan the same day: of 71 addresses in C's /24 that answer from abroad, only C and one other address (also
  443 only, no site on 80) are dark from Russia: blocks are per address, the range and the hoster stay reachable.
  Traces from a home provider and from a mobile operator (2026-12-10): packets to C die inside each Russian operator's
  network, where its neighbours' packets pass; a capture on C saw none arrive.

- alwaysdata (checked 2026-12-10): free plan 1 GB disk, 256 MB RAM, SSH as an ordinary user, websites of type User
  program behind their HTTPS proxy (listen on :: and the port in $PORT, 8100 here). **Proxies are forbidden:** the SSH
  login message says "You must not ... run applications in the background (e.g. AI agents, bots, proxies) ... may
  result in your account being suspended". Their terms PDF and help pages do not say it. Not usable for a VPN entry.
  Test against those rules at the user's own risk, 2026-12-10 21:26 +05: VLESS over XHTTP (`mode=packet-up`) with TLS by
  alwaysdata's front, from the home line in Russia with no other VPN: tunnel up, exit an alwaysdata address, 1 MB at
  8.1 Mbit/s (`mac/smoke-links.sh` v1.1, GO). Proves that a shared HTTPS front passes XHTTP from this line now; not
  load, not duration, not other networks; `mode=auto` untried with the program running.
  alwaysdata publishes no traffic limit: the pricing page gives the free plan only disk, RAM and CPU; the limits page
  lists no bandwidth or transfer limit (read 2026-12-10). Procedure and the exact rule texts: EMERGENCY-ALWAYSDATA.md.

- Commercial VPNs in Russia are blocked too, in waves (sources read 2026-12-10, not verified by us): the regulator
  reported access to 469 VPN services restricted by the end of February 2026 (https://habr.com/ru/news/1003760/);
  whole hosting ranges of popular VPNs banned in August and September 2026; on 2026-11-29 3 of 911 keys of a public
  VLESS key pool worked from Russia (https://te-st.org/2026/11/30/2602vpn/). They survive by many addresses and
  automatic switching. Reported detection signals (not volume as such): active probing, bursts of parallel TLS
  handshakes, a data budget of about 15-20 KB on suspect connections, the hosting range's reputation, the client's
  TLS fingerprint (https://www.avsisp.com/blog/our-takes/three-ways-russia-breaks-xray/, a hoster's own write-up).

- Russian services report VPN addresses (news report, not a published rule): "Dozhd" 2026-12-01, quoting Amnezia's
  developers: under unpublished April requirements of the Ministry of Digital Development, Russian services incl. Ozon,
  Wildberries and Avito "must detect VPN server IP addresses when users visit and pass the data on to restrict
  access"; active since late September; advice: no Russian services with the VPN on, their browser versions or a
  separate device (https://tvrain.tv/news/wildberries-ozon-i-avito-pomogajut-mintsifry-vyjavljat-i-blokirovat-vpn-amnezia-578968/).
  Amnezia reports over 90% of its Russian servers blocked by address and range in June 2026; AmneziaWG had about 63%
  successful attempts in Russia in late October (HopFox, via search summaries); a mechanism reported 2026-12-09 stops
  data after a few tens of KB on VLESS+Reality and AmneziaWG alike (https://www.securitylab.ru/news/585319.php).

- AmneziaCloud Hosting (https://amnezia.host/ru, read 2026-12-10): VPS for your own VPN, "you may install your own VPN
  or panel if its use is lawful"; from $5.25/month (1 vCPU, 1 GB, 20 GB SSD), -15% yearly; data centre Amsterdam,
  virtual locations (addresses of FI, US, CH, PL, EE on the same servers); foreign and Russian cards, SBP, crypto;
  "IP change on request" (price not stated); a paid "Cascade" service; operator OOO "AIMor", Yerevan, Armenia.
  Open before buying: the price of an IP change; how often its ranges are blocked from Russia (Amnezia reported over
  90% of its Russian servers blocked in June 2026). Candidate for server B next to Webdock (D-21).

- Free hosts with a shared HTTPS front, terms read 2026-12-10 (a sub-agent's survey; quotes from the pages):
  **forbid proxies or VPNs** in so many words: Render (acceptable-use "bypass network restrictions"), Railway ("operating
  proxies or anonymization services"), Koyeb ("proxy anonymization services"), Zeabur ("VPN and Proxy services"),
  Hugging Face ("proxies ... to bypass restrictions"; Docker Spaces now paid), Deno Deploy ("Forward proxy - VPN"), Vercel
  ("act as a VPN"), Netlify ("open proxies or VPNs"), Cloudflare ("virtual private network or other similar proxy
  services"; also throttled in Russia since 2025-06-09), Serv00 ("Proxy software VPN Tunneling software"), Leapcell.
  **No such clause found:** Fly.io (any Docker image behind *.fly.dev; card needed for the monthly allowance),
  Back4App Containers (Docker, 256 MB, 100 GB/month, no card), Northflank (card), Google Cloud Run (big cloud; 1 GiB
  free egress). Each has general wording that could be read against it; none tested from Russia. Glitch closed 2025-07.

- Free fronts, second survey (plan S1, 2026-12-11; a sub-agent's reading of official pages, quotes there, UNVERIFIED
  where marked). Ranked by technical fit, then rules: 1. **Back4App Containers** (no card, 0.25 CPU, 256 MB, 100 GB;
  "now fully supports WebSockets"; sleep and timeout not stated; no proxy clause, only "circumvent any technological
  measure ... of Back4app or any other third party"); 2. **Fly.io** (*.fly.dev; "No proxy idle timeout", autostop can
  be off; card for the $5 monthly allowance; rules only "proxying spam"); 3. **Uberspace** (DE; shell, any binary,
  WebSockets, idle HTTP closed after 3 min; first month free, then pay what you choose); 4. Northflank (card; *.code.run
  once flagged by Safe Browsing); 5. Scalingo (30-day trial); 6. Sliplane (48-h demo); 7. Red Hat Developer Sandbox (30
  days, pods deleted every 12 h). Forbid VPN/proxy in so many words: Clever Cloud, Zerops, Upsun, SnapDeploy (no
  WebSockets on free either). Dropped (no fit): DomCloud, Choreo, Okteto, Wasmer Edge, Sevalla, Adaptable, Cyclic,
  InfinityFree, x10hosting, HelioHost, CT8.pl (registration full). No source found that any of them is blocked in Russia.

- Routers and web-host fronts (2026-12-11, `tools/test/test-engine-front.sh`, local imitation: nginx with TLS forwarding
  plain HTTP to Xray): Podkop 0.7.24 hands XHTTP links to podkop-engine's own `tools decode-link` (r11+; ours
  1.14.6-pdk-r30) and builds WebSocket itself; the engine reached Xray through the TLS front with XHTTP packet-up,
  XHTTP auto and WebSocket. So the alwaysdata XHTTP link (proven from Russia with Xray, 2026-12-10) can serve the
  routers as one link (`router/podkop-set.sh` v1.1). This test covered single links only.
  Not proven: alwaysdata's own front passing WebSocket.

- Podkop 0.7.24 (its source at tag 0.7.24, commit da8bd40, read 2026-12-11): `main.local_domain_lists` names plain files,
  one domain per line (`podkop/files/usr/bin/podkop` configure_local_domain_lists), imported as sing-box `domain_suffix`
  rules (`usr/lib/rulesets.sh`), each line checked by `is_domain` (one label allowed, so `aws` is valid); maintained lists
  in `COMMUNITY_SERVICES` include youtube, russia_inside, cloudfront, discord, meta, telegram; `settings.routing_excluded_ips`
  excludes devices by their LAN address (commented in the shipped config). What router/podkop-lists.sh relies on.

- Duality on an existing Podkop installation (2026-12-16, [offline results](../evidence/EVIDENCE-duality-config-20261216.txt)).
  The [v1.0.0 installer](https://dualityvpn.io/router.sh) retrieves complete server links. It generates no local
  VPN keys. With two synthetic VLESS profiles, the same Podkop 0.7.24 outbound generator produced identical
  JSON in two isolated OpenWrt instances, one using the installer and one given only those links in URLTest.
  The kit engine 1.14.6-r30 accepted WebSocket and XHTTP together in this group. This corrects the earlier blanket
  XHTTP restriction. Live feed contents, connectivity and failover are unverified. [Configuration plan](src/pages/duality-beryl.html).

## Hardware

- GL-MT3000 Beryl AX: MediaTek MT7981B dual-core, 512 MB RAM, Wi-Fi 6, 2.5G WAN + 1G LAN, USB 3.0,
  USB-C 5 V / 3 A (no battery; works from a USB-C PD power bank of 15 W+), ~8 W typical. Official
  OpenWrt supported (25.12.5 current). Official store price $86.90; GL supports firmware 2 years after
  the last production batch. Stock firmware admin at http://192.168.8.1; SSID/key on the bottom label.
- GL-MT3000 regional versions (checked 2026-11-09): only two exist, **CN** (mainland China) and
  **Global**; "international" and "global" are names for the same Global version. GL.iNet staff: CN units lack the VPN
  and AdGuard Home features; Taobao/Tmall sell only CN; no official CN-to-Global conversion after
  2023-04 ("No, this isn't supported", 2025-06). How to tell: a CN unit comes with Chinese packaging and
  manual, and its stock admin UI has no VPN menu. CN units also turned up on Lazada Thailand.
  User reports only (UNVERIFIED): the region code sits in the Factory partition (offset 0x88), and
  vanilla OpenWrt flashes and works on CN units "the same as others". No source covers the Wi-Fi
  regulatory domain on CN units under vanilla OpenWrt.
  (https://forum.gl-inet.com/t/statement-on-the-purchase-of-products-in-mainland-china/29186,
  https://forum.openwrt.org/t/converting-gl-inet-mt3000-beryl-ax-from-cn-to-global/165159)
- GL-MT3600BE Beryl 7: official OpenWrt only since 25.12.5; MT7990 Wi-Fi driver still maturing
  (https://openwrt.org/toh/gl.inet/gl-mt3600be). Not used (D-06).
- D-Link DIR-825 rev. I1 (checked 2026-12-09; details and sources in DLINK-TW11-RUN.md): Realtek RTL8197FH-VG
  (datasheet; firmware files say RT8197G), 128 MB RAM, 128 MB SPI NAND. Factory firmware: per-port 802.1Q VLANs and
  Wi-Fi networks in VLANs; VPN only IPsec/PPTP/L2TP, no way to add programs (no VLESS). No OpenWrt image (main
  2026-12-09: DIR-825 B1 and C1 only); Realtek RTL819x ports are experimental, without Wi-Fi. Latest D-Link firmware
  for rev. I: 1.0.5 (file dated 2025-03-03, uploaded 2025-06-06); no checksums or release notes published; 1.0.1 not
  downloadable; no documented firmware recovery beyond a factory reset.
- GL.iNet official store does not ship to Russia. Georgian shop phone-ge.com looked like a scraped
  doorway shop (no legal details, identical prices across products): avoid prepayment there.

## Hosters

- Time4VPS: Lithuania; Linux VPS (KVM) plans; VPN explicitly an allowed use; 30-day money-back;
  payments card/PayPal/wire/Alipay/crypto; late payment: suspend +1 day, terminate +3, delete +7.
  Forbids VPN/proxy while ordering. Looking glass: https://lg.time4vps.com
- BuyVM: Luxembourg; Slice 1024 $3.50/mo, 2048 $7; refund only within 3 days and only card/PayPal;
  frequent out-of-stock with a Cloudzy banner; new-account verification can delay.
  Test file: https://speedtest.lu.buyvm.net/100MB.test
- Vultr: hourly; card link without deposit possible (some cards need $5); Destroy to stop billing.
  Test files: https://<code>-ping.vultr.com/vultr.com.100MB.bin (Frankfurt froze from RU-PC).

## Hosters: market check 2026-11-12

Leads came from an external research brief (summary: `resources/vps-research-brief-2026-11-12.md`; its prices
are unverified claims). Only what is listed below was checked.

- **freeze-check** community dataset (https://github.com/MarkSinD/freeze-check, `targets.tsv` and `REPORT.md`;
  article https://habr.com/ru/articles/1104904/). Its method:
  - Measured 2026-11-05/06 from one person in one city: a wired home ISP (run 2026-11-05 22:04 UTC) and Beeline LTE
    (2026-11-06 11:17 UTC); MTS checked by hand on 17 points only; a Latvian VPS as the control.
  - 435 points in 211 networks.
  - Each probe downloads the first 256 KB with `curl`, certificates not checked. PASS = 256 KB or the whole file
    arrived; FROZEN = 1 B to 64 KB; NONE = zero bytes. HTTP status is not part of the verdict.
  - Packet-level finding: the freeze starts after about 4.8 KB of small packets or 33 KB of full-size packets on
    wired, and after roughly 8 packets on mobile.
  - It tests provider test hosts, not customer VPS addresses.
- Its results for our candidates (home ISP / Beeline):
  - Time4VPS LT (AS212531): PASS / PASS, which agrees with our Phase 1 and the 12 h monitor.
  - **BuyVM LU** (AS53667): **FROZEN / NONE**. Our Phase 1 on the RU-PC office ISP got 2 MB at 9.3 Mbit/s, so the
    evidence is mixed.
  - Vultr Frankfurt and Amsterdam (AS20473): FROZEN / NONE. Stockholm was not in their list; ours passed.
  - HostHatch (AS63473): PASS / PASS on all six European points (AT, NL, NO, SE, CH, UK).
  - Webdock DK (AS44803): PASS / PASS.
  - Also PASS / PASS: Shock Hosting DE/PL/RO/UK (AS395092), Kuroit UK/NL (AS152586, AS203363), HostZealot
    SE/NL/PL/UK/CY, AltusHost NL/SE/CH/BG (AS51430), LiteServer NL (AS60404), YourServer LV/SE.
  - FROZEN or NONE: Hetzner, OVH (including resellers on its network), DigitalOcean, Scaleway, RackNerd Amsterdam.
- Checked by us on 2026-11-12: the freeze-check test hosts for Webdock, HostHatch Sweden and HostHatch Netherlands
  resolve (1.1.1.1) to addresses whose origin ASN (Team Cymru whois) is the provider's own (AS44803, AS63473). So
  they are not a CDN or proxy.
- **Our Phase 1 HostHatch result was a bad URL, not a block:** `http://lg.sto.hosthatch.com/100MB.test` returns
  HTTP 206 with 12 321 bytes of `text/html` (checked 2026-11-12 from Georgia). HostHatch was never measured by us.
- **Webdock** (Denmark; datacentre DK-DC1, Nørre Aaby; Danish company, VAT ID DK40630015). Pricing page read on
  2026-11-12:
  - VPS Essential: Xeon Gold, 1 vCPU, 2 GB RAM, 15 GB NVMe, dedicated IPv4 + IPv6, 1 Gbit/s port, 1 TB outgoing
    per month (incoming free, overage EUR 2.50/TB), EUR 2.15/month. Monthly or yearly billing, paid upfront; the
    yearly term gets no discount.
  - Webdock now offers only KVM virtual machines; LXD is deprecated
    (https://webdock.io/docs/webdock-control-panel/recommendations-and-guidelines/kvm-virtual-machines).
  - Images include a clean Ubuntu (seen by the user at order time); there are also web-server images (Nginx/Apache).
- Webdock terms (https://docs.webdock.io/terms-and-conditions, updated 2026-09-29):
  - VPNs and proxies are not mentioned. The service is "intended for legitimate websites, applications and related
    business workloads"; Tor relays, torrents and crypto workloads are prohibited.
  - No money-back guarantee or cooling-off period; ID checks possible (section 4); suspension without notice
    "where delay could increase harm" (section 14); Danish law.
- Webdock publishes official guides for running your own VPN on its servers:
  - https://docs.webdock.io/how-guides/app-installation-and-setup/how-to-set-up-wireguard-on-your-webdock-server/
    (updated 2025-12-23): "having your own personal VPN will ensure your privacy".
  - https://docs.webdock.io/how-guides/app-installation-and-setup/setting-opensource-vpn-openvpn/ (updated
    2025-09-30).
  - Webdock's site chatbot told the user (2026-11-12) that a personal Xray VPN is allowed. This is not a binding
    statement, and one of its links pointed to a misspelled domain (`webock.io`).
- **InterServer** (checked 2026-11-24, https://www.interserver.net/vps/): 1 Slice KVM, 1 vCPU / 2 GB / 40 GB SSD,
  2 TB transfer, USD 3/month, month to month, no money-back; locations New York, Dallas, Los Angeles only. US company,
  AS19318 (ipinfo.io). No Russian measurement found: not in the freeze-check table, no community report.
- Time4VPS price page returns HTTP 403 to automated reading (2026-11-24); third-party price listings disagree.
  Read prices in the client area.
- Time4VPS billing for server A, from its own invoices (read 2026-12-01; PDFs in `.private/billing/time4vps/`, never committed: they carry
  the buyer's name and address):
  - First period 2026-11-05 to 12-04: Linux 2 **EUR 2.40** net, paid by card; VAT 0 % (reverse charge, buyer
    outside the EU).
  - Pro-forma issued 2026-11-20 for 2026-12-05 to 2027-01-04: **EUR 7.99** net, VAT 0 %, "pay before 2026-12-05",
    payment method shown as PayPal. Unpaid by the due date: suspended, then terminated.
  - The card from the first payment was stored and an automatic charge was attempted on 2026-11-20 (declined). The
    ClientArea shows stored cards under Account -> Credit Cards; each service has a Service Auto Renewal switch.
    Their bot: a card is charged automatically only if it is saved and renewal is enabled.
  - Their support chat (2026-12-01): EUR 2.40 was a first-period promotion only; Linux 2 standard price is
    **EUR 7.99/month**; renewal discounts 15 % for 12 months (= EUR 81.50/year, arithmetic) and 25 % for 24 months
    (= EUR 143.82, arithmetic); promo codes do not apply to renewals; individual discounts only via a human agent.
