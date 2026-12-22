# DLINK-TW11: research and inspection plan (D-Link DIR-825 rev. I1)

For the user, before DLINK-TW11 goes on the desk. What it can and cannot do for VLANs and VLESS, then the steps in
order. Every step that changes the router is marked **APPROVAL** and waits for a yes. Terms: [glossary](GLOSSARY.md).
Researched 2026-12-09; the sources are listed at the end.

**Verdict: keep it on D-Link's own firmware.** The factory firmware does VLANs. It cannot run a VLESS client, and no
other firmware for this revision has drivers for its radios. VLESS stays on the GL-MT3000 routers ([D-06](DECISIONS.md)).
DLINK-TW11 can serve only as a plain router, switch or access point with VLANs. Do not flash anything but D-Link's
own I-revision file.

## Findings on the unit (2026-12-21)

Steps 1-3 ran. Where these differ from the research below, they win.

- **Operator firmware, not D-Link's own:** the summary page says hardware I1, firmware **4.0.7** built 2022-03-24,
  image `DIR_825I_RT8197G_MTS` (a build for the operator MTS). The label's 1.0.1 is not what runs. D-Link's folder
  has no MTS build, so 4.0.7 cannot be reinstalled from any published file.
- **Address 192.168.1.1**, not 192.168.0.1 (`mac/router-reach.sh`: route over the cable, web page answers). So the
  Mac's Wi-Fi may stay on another network during the steps (the session needs the internet); only the WAN port stays empty.
- **Hidden remote management:** the settings backup (step 3) has TR-069 switched on, with an operator management
  server and login filled in and a report every 5 hours; port 7547 accepts its commands. The menu shows no TR-069,
  Telnet or SSH page; the backup has SSH and Telnet services, both off.
- **How an upload is checked** (read from the code of D-Link's WW 1.0.4, WW 1.0.5 and DIR_825R 4.5.1 images): size,
  an end marker, then a signature, MD5 of a per-line key and the file (recomputed here: it matches all three files).
  WW 1.0.4 and 1.0.5 share one key, the R line has another. A wrong key ends with "Wrong signature!" before the
  writing tool runs. A manual upload checks no model name. MTS's own code is not public: HYPOTHESIS 85% it checks
  the same way, so a WW file it does not accept is refused with nothing written.
- **The WW firmware carries its own bootloader** (`/bin/uboot.img`, the same in 1.0.4 and 1.0.5) and writes it on
  first start when the one in place differs: the power must stay on for 10 minutes after the update.
- **Plan:** a full snapshot of the MTS state first (`mac/device-snapshot.sh`, if SSH can be opened), then WW 1.0.5
  directly (the same key and bootloader as 1.0.4, so 1.0.4 first adds a risky moment and no safety), with factory
  settings, then TR-069 checked off. A refusal leaves 4.0.7 in place.

## Result (2026-12-21): standard D-Link 1.0.5

- The update from MTS 4.0.7 to WW 1.0.5 (local upload, factory settings on) was accepted and booted. After it the
  router answers at **192.168.0.1**, the interface shows `DIR-825 HW:I1 FW:1.0.5`, and `/VERSION` names
  `DIR_825I_RT8197G_WW` 1.0.5.
- **Nothing of MTS is left in the flash** (`mac/device-snapshot.sh` v1.1: all eleven partitions read, each MD5 equal
  to the device's own): both firmware banks (the router keeps two, `kernel`/`rootfs` and their `(bank2)` copies)
  hold byte-for-byte D-Link's 1.0.5 kernel and file system; the boot partition starts with the WW bootloader
  (`/bin/uboot.img`); no other file system image and no MTS name are in the 128 MB. The MTS state survives only in
  the settings backup and the screenshots (private folder).
- **TR-069 is on by default in the WW firmware** (Functions > Advanced > TR-069 Client: client on, server address from
  DHCP on, requests on port 8999, no server set). Turned off by hand, with its inform and DHCP switches.
- SSH, when switched on, logs `admin` into a BusyBox shell that is not root: it can read the flash, not every file.
  Settings live in D-Link's own settings database; `dmsc -r <request>` is its command-line client (not tried yet).
  BusyBox here has no `sed`, `cut`, `id`, `netstat` or `df`; `md5sum` and `tar` exist only as `busybox md5sum`/`tar`.
- **Nothing is stored to clean:** the file system is read-only; logs and run-time files live in RAM (`/tmp`,
  `/system`) and go at each restart; `config` holds 5.8 KB of settings, `reserved` is empty, `MAC` is factory data.
- **Cleanup, by hand in the web interface, then proven** (`mac/device-services.sh` v1.1,
  [evidence](../evidence/EVIDENCE-device-services-20261221-171944.txt)): UPnP IGD and NAT-PMP off, WPS off (its
  program `wscd` stopped some time after Apply), remote access list empty, automatic update check off, TR-069 off.
  Result AS EXPECTED: `miniupnpd`, `wscd`, `tr069`, `telnetd` not running; nothing on 1900, 5351, 8999, 23. Remote
  access and the update check are settings a process list cannot show: the pages are their evidence. A new settings
  backup (1.0.5) is in the private folder, next to the MTS one. SSH is switched off again at the end.
- Still listening on the LAN: DNS and address server (53, 67, 547), the web interface (80, 443; 81, 4443, 4445 of
  unknown purpose, HYPOTHESIS 70% the web server's own), local names (5353, 5355; `dlinkrouter.local`), 137.
  The WAN port is empty, so nothing faces the internet.
- **Speed on the provider's line** (TPLINK-2195 unplugged, DLINK-TW11's WAN borrowing its MAC, `mac/speed-test.sh`):
  cable 69.9 (Google) / 75.6 (Selectel) Mbit/s down, 45.1 up, the same as TPLINK-2195 by cable on 2026-12-06, so the
  line is the limit ([evidence](../evidence/EVIDENCE-speed-dlink-provider-20261221-174949.txt)); Wi-Fi with Band
  Steering 68.0 / 51.4 down, 44.0 up, but the Mac joined 2.4 GHz (channel 1, 20 MHz, 144 Mbit/s link) despite 5 GHz
  preferred ([evidence](../evidence/EVIDENCE-speed-dlink-wifi-20261221-180745.txt)). Its 5 GHz is not measured. An
  earlier Wi-Fi run was void: it went through the Mac's own tunnel (LESSONS L92). Afterwards the MAC went back to
  default and the line back to TPLINK-2195; DLINK-TW11 is unplugged and kept as it is (user).

## 1. What it is

| Item | Finding | Proven by |
|---|---|---|
| Model, revision | DIR-825, hardware rev. I1; firmware 1.0.1 on the label | the label (the user) |
| Processor | Realtek RTL8197FH-VG, 1 GHz, MIPS | D-Link datasheet for rev. I (v1.0.3, 2025-01-24) |
| Memory, storage | 128 MB DDR2, 128 MB SPI NAND | the same datasheet |
| Ports, radio | 1 WAN and 4 LAN gigabit, USB 2.0; AC1200 2x2 MU-MIMO | the same datasheet |
| Firmware family | D-Link's file names say `DIR_825I_RT8197G_WW`, while the datasheet says RTL8197FH. The step 2 log shows what the router itself reports. | D-Link FTP folder listing |

## 2. The factory firmware

- **VLANs: yes**, according to the user manual for rev. I (v1.0.3), section "VLAN" (Settings / Internet / VLAN):
  - Two VLANs exist by default. LAN holds the LAN ports and Wi-Fi and cannot be deleted. WAN holds the WAN port.
  - A new VLAN has a name, a VLAN ID and a QoS priority. Each port is set to **Untagged**, **Tagged** (802.1Q) or
    Excluded. Each Wi-Fi network is set to Untagged or Excluded, so a separate Wi-Fi network can have its own VLAN.
    A port or Wi-Fi network must first be set to Excluded in the LAN VLAN.
  - "Create interface" on: the VLAN becomes a WAN interface. Off: the VLAN bridges between its ports (meant for IPTV).
  - WAN, IPTV and VoIP connections can use a VLAN ID.
  - Guest Wi-Fi and several networks per radio (MBSSID) are supported.
  - **Unknown:** whether a VLAN in bridge mode can have its own subnet and address server (DHCP), and whether the
    router keeps that VLAN apart from LAN. The manual does not say. Step 4 tests this.
- **VLESS: no.** The firmware's only VPNs are IPsec (IKEv1/IKEv2), PPTP and L2TP (L2TP also over IPsec). It has no
  package manager or way to add programs. Turning on SSH or Telnet (Management / Telnet/SSH, off by default) opens
  D-Link's own command line, not a Linux shell where programs can be installed. **HYPOTHESIS 80%:** the manual does
  not describe that command line.
- **Version limits:** EasyMesh needs firmware 1.0.3 or later (D-Link product page). Nothing else in the manual
  depends on the version. D-Link gives no release notes for 1.0.3, 1.0.4 or 1.0.5.

## 3. OpenWrt and other firmware

- **Official OpenWrt: none for rev. I1.** OpenWrt's source (main, commit `3d292e8`, 2026-12-09) builds DIR-825
  images only for revisions B1 and C1, which use Atheros chips. It has no build for the RTL8197 chip. Never use a
  B1, C1, R or G image on this router.
- **Unofficial OpenWrt ports for Realtek RTL819x:** these are community branches on the OpenWrt forum. One user
  reported an RTL8197F-VG booting (February 2026). The work so far is on Ethernet and switch acceleration. Nobody
  reports working Wi-Fi, and none mentions a DIR-825. Not usable: no image exists for this router, there is no Wi-Fi,
  and no recovery path is documented.
- **DD-WRT, Gargoyle, Padavan and others:** no build for DIR-825 rev. I1 was found.
- **Conclusion:** no firmware other than D-Link's qualifies. Nothing gets flashed except D-Link's file in section 5.

## 4. Backup and recovery: what is documented

| Need | Documented way | Limits |
|---|---|---|
| The settings | Management / Administration, **Backup**: a file of all settings downloaded by the browser. **Restore** loads it back. | Holds passwords (Wi-Fi, admin, provider): treat it as a secret |
| The whole factory firmware, a flash dump | **None.** There is no menu, documented bootloader or serial procedure for this revision. | Reading the NAND chip directly would need opening the case and unknown tools: not planned |
| The installed version, 1.0.1 | **Not downloadable.** D-Link's folder has only 1.0.3, 1.0.4 and 1.0.5 for rev. I. | After an update, going back to 1.0.1 is impossible. A downgrade to 1.0.3 is not documented. |
| A bad setting | RESET button held 10 s with the power on: factory settings | Clears everything; restore the settings file afterwards |
| A failed firmware update | Only: the Internet LED blinking fast means "emergency mode: restore the factory settings with RESET" | **No documented upload of firmware in emergency mode.** If an update breaks the router, recovery is not proven. |

The OpenWrt wiki describes a D-Link recovery page on 192.168.0.1 for other models (DIR-882 and others). Nothing shows
it exists on this revision, and it is not relied on.

## 5. Latest official firmware for rev. I

| Version | File on D-Link's server (folder `pub/Router/DIR-825/Firmware/` on ftp.dlink.ru, over https) | Uploaded | Size, bytes | SHA-256 (computed here on download) |
|---|---|---|---|---|
| **1.0.5** | `2025.03.03-12.36_DIR_825I_RT8197G_WW_1.0.5_release.bin` | 2025-06-06 | 11489319 | `0d8d0a26c3ad95be6ba6144e73b5058f900264d18dcf3c4e71193ec759e6b67e` |
| 1.0.4 | `2021.12.02-10.43_DIR_825I_RT8197G_WW_1.0.4_release.bin` | 2021-12-06 | 11259943 | `4d60874f0d5028fa8066369852cee24f58d22662d85852b0155331bf08095f78` |
| 1.0.3 | `2021.03.02-12.14_DIR_825I_RT8197G_WW_1.0.3_release.bin` | 2021-03-10 | 11419686 | `29d9f7d1b82691921b92a058a5534f260d3819efa97f2ada6c7073417885830b` |

- D-Link publishes **no checksums and no release notes** for these files. The checksums above prove only that a
  later download is the same file. They do not prove D-Link built it.
- All three files start with the same Realtek header (`cr6b`).
- **Compatibility:** `DIR_825I` is the only rev.-I file name in the folder, and `WW` reads as worldwide (not stated
  by D-Link). The `DIR_825R` and `DIR_825E` files in the same folder are for other revisions: **never use them.** The
  check that counts is the router's own **Check for updates** (step 2), which shows what D-Link's update server offers
  this unit.
- Documentation downloaded (the same folder's `Description/` and `Data_sh/`): user manual v1.0.3 EN
  (`38aad4ff…a44d`), datasheet v1.0.3 2025-01-24 EN (`48286c1f…5f6f`).

## 6. The steps

Wiring for every step: **Mac Wi-Fi off**. The Mac's network cable goes into DLINK-TW11's **LAN 1**. Nothing goes in
its WAN port, so it stays apart from TPLINK-2195 and the home network. Its default address, 192.168.0.1, is also
TPLINK-2195's address. With Wi-Fi off and the WAN port empty, the two never meet.

### Step 1: reach it (read-only, 1 minute)

```
mkdir -p .private/work/logs/dlink-tw11
bash mac/router-reach.sh --router 192.168.0.1 --log-dir .private/work/logs/dlink-tw11
```
Expected: the Mac has an address in 192.168.0.x, the route uses the cable, and the web page answers on port 80.
The verdict will read NOT ANSWERING because SSH is off on this router. That is expected here. Share the log path.

### Step 2: look, change nothing (read-only, 10 minutes)

Browser: `http://192.168.0.1`, user `admin`. **If a setup wizard appears or a new password is demanded, stop and
tell me.** The router has then been reset, and setting a password is a change.

Write down, or take a screenshot of each:
- the summary page: model, hardware revision, **firmware version and build date**
- Settings / Internet / **VLAN**: the list, and the LAN and WAN rows opened
- the Wi-Fi networks (names only, no keys) and whether a guest network exists
- Management / **Firmware Update**: the current version, and whether automatic checking is on. Then press
  **CHECK FOR UPDATES** only, never UPDATE FIRMWARE. Write down what it offers. That is D-Link's answer for this unit.
- Management / Telnet/SSH: on or off

Screenshots go to `.private/work/logs/dlink-tw11/`. They show the Wi-Fi names, so they are never committed.

### Step 3: back up the settings (read-only for the router, 2 minutes)

Management / Administration, **Backup**. Move the downloaded file to `.private/work/logs/dlink-tw11/` and check it:
```
ls -l .private/work/logs/dlink-tw11/
shasum -a 256 .private/work/logs/dlink-tw11/*
```
Expected: one file of a few kB, not empty. Afterwards, seal it like any secret
(`bash tools/private-lock.sh seal work/logs/dlink-tw11/<file>`). A full firmware dump is not possible (section 4).

### Step 4: VLAN test (APPROVAL: changes settings; 30 minutes)

Proves 802.1Q tagging on a port, a Wi-Fi network in a VLAN, and whether the VLAN stays apart from LAN.
1. On the router: set LAN 4 and the guest Wi-Fi to **Excluded** in the LAN VLAN. Add a VLAN `TEST`, ID `20`,
   Create interface **off**, LAN 4 **Tagged**, guest Wi-Fi **Untagged**.
2. On the Mac: System Settings, Network, `...`, Manage Virtual Interfaces, New VLAN: ID `20` on the cable adapter,
   with a manual address `192.0.2.2/24`. The cable moves to LAN 4.
3. A phone on the guest Wi-Fi with a manual address `192.0.2.3/24`.
4. The test runs from a committed script, written before step 4 runs (convention 7): the Mac reaches `192.0.2.3`
   through VLAN 20, and does **not** reach `192.168.0.1` through VLAN 20.
5. Undo: delete VLAN `TEST`, set LAN 4 and the guest Wi-Fi back to Untagged in LAN, and remove the Mac's VLAN
   interface. If anything is unclear, use RESET and restore the step 3 file.

### Step 5: third-party firmware: not done

No firmware qualifies (section 3), and recovery from a failed flash is not documented (section 4).

### Step 6: recover the factory state (if step 4 leaves a mess)

RESET held 10 s with the power on, then Management / Administration, **Restore** with the step 3 file. The
firmware stays as it is: 1.0.1 cannot be reinstalled from D-Link (section 4).

### Step 7: update to 1.0.5 (APPROVAL: one-way; 5 minutes)

Only if step 2 confirms rev. I1 and Check for updates offers 1.0.5 or nothing newer. The step 3 backup must exist.
1. On the Mac, the file must match section 5:
   `shasum -a 256 <the file>` must print `0d8d0a26c3ad95be6ba6144e73b5058f900264d18dcf3c4e71193ec759e6b67e`.
2. Wired only. Management / Firmware Update, Local Update, choose the file, leave "Restore factory defaults"
   **off**, then UPDATE FIRMWARE. **Never cut the power.** Wait for the reboot (about 2 minutes).
3. Check: the summary page says 1.0.5, and the VLAN list and Wi-Fi networks are as before. If it misbehaves, use
   Factory and then Restore with the step 3 file.

**Risk:** if the update fails partway, the router may not come back, and no documented way exists to load firmware
into it then (section 4). Going back to 1.0.1 is impossible.

## Open questions, each with what would settle it

- Rev. I1 chip, RTL8197F or RTL8197G: the step 2 summary page, or the label.
- Bridge-mode VLAN with its own subnet and address server: step 4.
- The 1.0.1-to-1.0.5 change list: none published. Only D-Link support could provide it.
- A firmware upload in emergency mode: only D-Link support could confirm it.

## Sources

- D-Link product page, DIR-825 (rev. R4 and I1): https://dlink.ru/mn/products/5/2563.html
- D-Link firmware folder (listing read 2026-12-09): https://ftp.dlink.ru/pub/Router/DIR-825/Firmware/
- User manual, rev. I, v1.0.3 (VLAN, Administration, Telnet/SSH, Firmware Update, LEDs, RESET):
  https://ftp.dlink.ru/pub/Router/DIR-825/Description/
- Datasheet, rev. I, v1.0.3 2025-01-24: https://ftp.dlink.ru/pub/Router/DIR-825/Data_sh/
- OpenWrt source, image definitions (main `3d292e8`): https://github.com/openwrt/openwrt (`target/linux/*/image`)
- OpenWrt forum, Realtek RTL8196E/97D/97F port: https://forum.openwrt.org/t/working-realtek-soc-rtl8196e-97d-97f-in-last-master/70975
- OpenWrt wiki, DIR-825 hardware table (blocked to automated reading on 2026-12-09; seen only through a search
  summary, which lists no rev. I1): https://openwrt.org/toh/d-link/dir-825
- OpenWrt wiki, D-Link recovery GUI (other models): https://openwrt.org/docs/guide-user/installation/recovery_methods/d-link_recovery_gui
