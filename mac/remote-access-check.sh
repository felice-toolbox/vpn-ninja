#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2034,SC2329  # parameters from lib/params.sh; P_SUMMARY_QUIET is read by lib/params.sh; S is called as an argument of run
# remote-access-check.sh v1.1 - read-only inventory of what could let someone reach this Mac or watch it: the sharing
# switches, remote-access programs, what listens and what is connected, background items, privacy permissions (screen,
# control, keystrokes, all files), device management and profiles, system and kernel extensions, VPNs and proxies,
# added certificates, the firewall, and running programs that are not part of macOS. Changes nothing.
#
# The user's request (2026-12-11). Asks the Mac password once (sudo) for the parts that need it; without it those parts
# say so and the rest still runs. The privacy permissions need Full Disk Access for the Terminal (Privacy & Security ->
# Full Disk Access), else that section says so. Finds ordinary and approved software; well-hidden spyware can evade any
# check run on the machine itself.
# v1.1: without sudo, a part that needs it says "skipped" instead of "none".
# Writes <log-dir>/EVIDENCE-remote-access-check-<time>.txt (it may hold local names and paths: keep it out of the
# repository).
#
# Usage:  bash mac/remote-access-check.sh --log-dir /tmp/sec-check
# Time: about a minute.
# Works with the bash macOS ships (3.2); built-in tools only.
# Exit: 0 done, 2 wrong usage.
set -u
root=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=mac/lib-field.sh
. "$root/mac/lib-field.sh"
p_def out_dir --log-dir req logdir - "folder for the log"
p_parse "$@"
P_SUMMARY_QUIET=1
p_complete
log="$out_dir/EVIDENCE-remote-access-check-$(date -u +%Y%m%d-%H%M%S).txt"
f_begin remote-access-check.sh 1.1 "$log"
echo "Expected time: about a minute."
sec() { printf '\n==== %s ====\n' "$1"; }
run() {   # TITLE COMMAND... : the command, then its output (errors included), indented
  printf '\n-- %s\n   $ %s\n' "$1" "${*:2}"
  "${@:2}" 2>&1 | sed 's/^/   /'
}
sudo_ok=0
echo; echo "The Mac password is asked once (sudo); press Ctrl+C at the prompt to run without the parts that need it."
if sudo -v; then sudo_ok=1; else echo "   no sudo: the parts that need it are skipped"; fi
S() { if [ "$sudo_ok" = 1 ]; then sudo -n "$@"; else echo "(skipped: needs sudo)"; fi; }

R() {   # TITLE SHELL-LINE: a line that needs sudo; without it, said so (never an empty answer read as "none")
  if [ "$sudo_ok" = 1 ]; then run "$1" sh -c "$2"; else run "$1" echo "(skipped: needs sudo)"; fi
}

sec "1. This Mac"
run "macOS" sw_vers
run "who is logged in" who

sec "2. Sharing switches (Settings: General -> Sharing)"
run "Remote Login (SSH)" S systemsetup -getremotelogin
R "screen sharing, remote management, file sharing services loaded" "sudo -n launchctl list 2>/dev/null | grep -i -E 'screensharing|ARDAgent|smbd|AppleFileServer|sshd' || echo 'none loaded'"
run "Remote Management settings" sh -c "defaults read /Library/Preferences/com.apple.RemoteManagement 2>/dev/null || echo 'no Remote Management settings file'"

sec "3. Remote-access programs running"
run "known remote-access tools" sh -c "ps axo pid,user,comm | grep -i -E 'teamviewer|anydesk|rustdesk|splashtop|logmein|screenconnect|connectwise|remotix|vnc|chrome remote|ardagent|screensharingd|parsec|jump desktop|nomachine' | grep -v grep || echo 'none running'"

sec "4. Network: listening and connected"
run "listening (TCP)" S lsof -nP -iTCP -sTCP:LISTEN
R "listening (UDP, non-Apple)" "sudo -n lsof -nP -iUDP 2>/dev/null | grep -v -E '^(mDNSRespo|rapportd|identitys|sharingd|airportd|bluetoothd|WiFiAgent|netbiosd|timed|symptomsd|configd|launchd) ' || true"
run "connected (TCP)" lsof -nP -iTCP -sTCP:ESTABLISHED
run "the firewall" sh -c "/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate; /usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode"

sec "5. Background items (Settings: General -> Login Items & Extensions, and more)"
run "startup folders" ls -la /Library/LaunchAgents /Library/LaunchDaemons "$HOME/Library/LaunchAgents"
R "all background items (sfltool)" "sudo -n sfltool dumpbtm 2>/dev/null | grep -E '^ +(Name|Type|Disposition|Identifier|Executable Path):' || echo 'none listed'"

sec "6. Privacy permissions (screen, control, keystrokes, all files)"
q="select service, client, auth_value from access where auth_value = 2 and service in ('kTCCServiceScreenCapture','kTCCServiceAccessibility','kTCCServiceListenEvent','kTCCServicePostEvent','kTCCServiceSystemPolicyAllFiles','kTCCServiceRemoteDesktop') order by service;"
R "system permissions" "sudo -n sqlite3 '/Library/Application Support/com.apple.TCC/TCC.db' \"$q\" 2>&1 || true"
run "this user's permissions" sh -c "sqlite3 \"\$HOME/Library/Application Support/com.apple.TCC/TCC.db\" \"$q\" 2>&1 || true"
echo "   ('authorization denied' or 'unable to open' above: give Terminal Full Disk Access, reopen it, run again)"

sec "7. Device management and profiles"
run "management enrolment" profiles status -type enrollment
R "configuration profiles" "sudo -n profiles show -type configuration 2>/dev/null | grep -E 'attribute: (name|organization|profileIdentifier)' || echo 'none'"

sec "8. System and kernel extensions"
run "system extensions" systemextensionsctl list
run "kernel extensions not from Apple" sh -c "kmutil showloaded --list-only 2>/dev/null | grep -v com.apple || echo 'none'"

sec "9. VPNs, proxies, DNS"
run "VPN connections known to the system" scutil --nc list
run "proxies" scutil --proxy
run "DNS resolvers in use" sh -c "scutil --dns | grep -E 'nameserver\\[' | sort -u"

sec "10. Certificates added to the system keychain"
run "system keychain certificates" sh -c "security find-certificate -a /Library/Keychains/System.keychain 2>/dev/null | grep '\"labl\"' || echo 'none'"

sec "11. Running programs that are not part of macOS"
run "non-system processes" sh -c "ps axo pid,user,comm | grep -v -E ' /System/| /usr/(libexec|sbin|bin)/| /sbin/|^ *PID'"

sec "12. Installed applications"
run "/Applications" ls /Applications
run "your own Applications folder" sh -c "ls \"\$HOME/Applications\" 2>/dev/null || echo 'none'"

f_end DONE 0
