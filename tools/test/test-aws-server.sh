#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2015,SC2034,SC2012  # check expressions are evaluated later by check() (they read logf), on
# purpose; ok/bad never fail; ls -t picks the newest of the tool's own log names
# Test for aws/aws-server.sh: a fake AWS CLI on PATH (tools/test/aws-stub.sh, state in files, every call recorded,
# unknown calls fail), no network and no AWS account, writes only under a temporary directory. Cases: aws.env missing,
# with an unknown key, and with a command in it (never run); create makes the network, firewall, key and instance in
# order and records the address (account masked, no secret in the log); create again makes nothing; allow replaces
# the VPN list (one added, one removed per port, SSH untouched); stop then start gives a new address, logged with the
# router command; status; create without --yes and no terminal is refused before any write; delete removes
# everything in the order AWS needs; erase-all needs ERASE and then leaves nothing; bad addresses and a private key
# refused.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d) || exit 2
trap 'rm -rf -- "$tmp"' EXIT
fails=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
mkdir -p "$tmp/bin" "$tmp/state" "$tmp/inst"
cp "$root/tools/test/aws-stub.sh" "$tmp/bin/aws"; chmod +x "$tmp/bin/aws"
# a fake ssh-add: records its arguments and what the askpass program gave it (the real one would use the Keychain)
cat > "$tmp/bin/ssh-add" <<STUB
#!/usr/bin/env bash
echo "ssh-add \$*" >> "$tmp/ssh-add.calls"
case " \$* " in *" -d "*) exit 0 ;; esac
[ -n "\${SSH_ASKPASS:-}" ] && [ "\${SSH_ASKPASS_REQUIRE:-}" = force ] && "\$SSH_ASKPASS" > "$tmp/ssh-add.got"
STUB
chmod +x "$tmp/bin/ssh-add"
printf 'AWS_ACCESS_KEY_ID=AKIAEXAMPLEEXAMPLE00\nAWS_SECRET_ACCESS_KEY=secretSECRETsecretSECRET\n' > "$tmp/aws.env"
run() {   # EXPECTED-EXIT ARGS...: sets rc, out (stdout+stderr), logf (the newest evidence log)
  local want="$1"; shift; rc=0
  AWS_STUB_DIR="${STATE:-$tmp/state}" PATH="$tmp/bin:$PATH" P_NONINTERACTIVE=1 bash "$root/aws/aws-server.sh" \
    --env "$tmp/aws.env" --instances-dir "$tmp/inst" "$@" > "$tmp/out" 2>&1 < /dev/null || rc=$?
  out="$tmp/out"; logf=$(ls -t "$tmp"/inst/*/logs/EVIDENCE-* 2>/dev/null | head -n 1 || true)
  [ "$rc" -eq "$want" ] || echo "     (exit $rc, wanted $want: $(tail -n 3 "$out" | tr '\n' ' '))"
}
calls() { grep -c -E "$1" "$tmp/state/calls" 2>/dev/null || true; }
reset_calls() { : > "$tmp/state/calls"; }
create=(--action create --name D --ssh-from "203.0.113.7/32 198.51.100.9/32" --allow "203.0.113.7/32 198.51.100.0/24" --yes)

run 2 --env "$tmp/none.env" "${create[@]}"; check "missing aws.env: exit 2" '[ "$rc" = 2 ] && grep -q "aws.env.example" "$out"'
printf 'AWS_ACCESS_KEY_ID=x\nAWS_SECRET_ACCESS_KEY=y\nEVIL=$(touch %s/pwned)\n' "$tmp" > "$tmp/bad.env"
run 2 --env "$tmp/bad.env" "${create[@]}"; check "unknown key refused, nothing in it runs" '[ "$rc" = 2 ] && grep -q "unknown key .EVIL" "$out" && [ ! -e "$tmp/pwned" ]'
printf '# bash style\r\n  export AWS_ACCESS_KEY_ID="AKIAEXAMPLEEXAMPLE00"\r\nexport\tAWS_SECRET_ACCESS_KEY='"'"'secretSECRETsecretSECRET'"'"'   # a comment\n  AWS_SESSION_TOKEN=\n' > "$tmp/export.env"
STATE="$tmp/state-x" run 1 --env "$tmp/export.env" --action status --name Z
check "an env file in export form (indented, quoted, CRLF, comment) is read" '! grep -q "unknown key\|error:" "$out"'
check "export form: the exact values (quotes, comment, CRLF removed; empty token unset)" 'bash -c ". \"$root/aws/lib-aws.sh\"; aws_env_load \"$tmp/export.env\" && [ \"\$AWS_ACCESS_KEY_ID\" = AKIAEXAMPLEEXAMPLE00 ] && [ \"\$AWS_SECRET_ACCESS_KEY\" = secretSECRETsecretSECRET ] && [ -z \"\${AWS_SESSION_TOKEN+set}\" ]"'
printf 'export AWS_ACCESS_KEY_ID\nAWS_SECRET_ACCESS_KEY=y\n' > "$tmp/noeq.env"
run 2 --env "$tmp/noeq.env" --action status --name Z; check "a line without = is refused, named" '[ "$rc" = 2 ] && grep -q "no = in line" "$out"'
run 2 --action create --name D --ssh-from 203.0.113.7 --yes; check "bad --ssh-from: exit 2" '[ "$rc" = 2 ]'
mkdir -p "$tmp/specs2" "$tmp/specs-bad" "$tmp/state2"
cp "$root/aws/specs/stockholm-t3micro.json" "$tmp/specs2/"
python3 - "$tmp" <<'PY'
import json, sys
t = sys.argv[1]
s = json.load(open(f"{t}/specs2/stockholm-t3micro.json"))
s.update(description="other", region="eu-central-1", zone="b", instanceType="t3.nano", diskGiB=12, vpnPorts=[443])
json.dump(s, open(f"{t}/specs2/frankfurt-nano.json", "w"))
s["instanceTyp"] = s.pop("instanceType"); json.dump(s, open(f"{t}/specs-bad/typo.json", "w"))
PY
run 2 "${create[@]}" --specs-dir "$tmp/specs2"; check "two specs, none named, no terminal: exit 2" '[ "$rc" = 2 ] && grep -q "name one with --spec" "$out"'
python3 - "$tmp" <<'PY'
import json, os, sys
t = sys.argv[1]
s = json.load(open(f"{t}/specs2/stockholm-t3micro.json")); s["diskEncrypted"] = False
os.makedirs(f"{t}/specs-plain", exist_ok=True); json.dump(s, open(f"{t}/specs-plain/plain.json", "w"))
PY
run 2 "${create[@]}" --specs-dir "$tmp/specs-plain"; check "a spec with an unencrypted disk: exit 2" '[ "$rc" = 2 ] && grep -q "diskEncrypted: must be true" "$out"'
mkdir -p "$tmp/state4"; STATE="$tmp/state4" STUB_UNENCRYPTED=1 run 1 --action create --name G --ssh-from 203.0.113.7/32 --yes
check "AWS reports the disk unencrypted: FAILED, said plainly" '[ "$rc" = 1 ] && grep -q "is NOT encrypted" "$out" && grep -q "^DISK_ENCRYPTED=no$" "$tmp/inst/server-g/state/state.env"'
run 2 "${create[@]}" --specs-dir "$tmp/specs-bad"; check "a spec with an unknown key: exit 2, the key named" '[ "$rc" = 2 ] && grep -q "unknown key(s) instanceTyp" "$out"'
run 2 "${create[@]}" --specs-dir "$tmp/specs2" --spec missing; check "a spec that does not exist: exit 2" '[ "$rc" = 2 ] && grep -q "no specification .missing" "$out"'
STATE="$tmp/state2" run 0 --action create --name E --ssh-from 203.0.113.7/32 --allow "203.0.113.7/32" --yes --specs-dir "$tmp/specs2" --spec frankfurt-nano
check "--spec picks the second spec: its region, zone, type, disk and ports" '[ "$rc" = 0 ] && grep -q "availability-zone eu-central-1b" "$tmp/state2/calls" && grep run-instances "$tmp/state2/calls" | grep -q -- "--instance-type t3.nano" && grep run-instances "$tmp/state2/calls" | grep -q "VolumeSize=12" && ! grep -q "^8443 " "$tmp/state2/rules" && grep -q "^SPEC=frankfurt-nano$" "$tmp/inst/server-e/state/state.env" && grep -q "^REGION=eu-central-1$" "$tmp/inst/server-e/state/state.env"'
STATE="$tmp/state2" run 1 --action create --name E --ssh-from 203.0.113.7/32 --yes --specs-dir "$tmp/specs2" --spec stockholm-t3micro
check "another spec for an existing server: REFUSED" '[ "$rc" = 1 ] && grep -q "REFUSED (server E was made from spec frankfurt-nano" "$out"'
STATE="$tmp/state2" run 0 --action delete --name E --yes; check "server E deleted" '[ "$rc" = 0 ]'
run 1 --action start --name X; check "an unknown server: UNKNOWN SERVER" '[ "$rc" = 1 ] && grep -q "UNKNOWN SERVER" "$out"'
# At a terminal a wrong answer is asked again (the user, 2026-12-22): the answers come from a file (AWS_TTY_IN).
mkdir -p "$tmp/state3"; printf '%s\n' creat create "bad name!" F 203.0.113.7/32 203.0.113.7/32 9 1 maybe y > "$tmp/answers"
STATE="$tmp/state3" AWS_FORCE_TTY=1 AWS_TTY_IN="$tmp/answers" run 0 --ssh-from 203.0.113.7 --allow "x"
check "terminal: wrong action, name, addresses, spec number and y/n each asked again, then CREATED" '[ "$rc" = 0 ] && grep -q "^Status:     CREATED (server F" "$out" && [ "$(grep -c "not valid" "$out")" = 5 ] && grep -q "answer y or n" "$out"'
check "terminal: the log shows the corrected values, not the first wrong ones" 'f=$(ls -t "$tmp"/inst/server-f/logs/EVIDENCE-aws-create-* | head -n 1); grep -q "^Values used: --ssh-from=203.0.113.7/32 --allow=203.0.113.7/32$" "$f"'
check "terminal: no message before the first answer" '! head -n 3 "$out" | grep -q "not valid"'
printf 'creat\n' > "$tmp/answers"
STATE="$tmp/state3" AWS_FORCE_TTY=1 AWS_TTY_IN="$tmp/answers" run 2 --ssh-from 203.0.113.7/32
check "terminal: answers run out: exit 2, no endless loop" '[ "$rc" = 2 ] && grep -q "no more input\|not valid" "$out"'
printf '%s\n' erase "" > "$tmp/answers"
STATE="$tmp/state3" AWS_FORCE_TTY=1 AWS_TTY_IN="$tmp/answers" run 1 --action erase-all
check "terminal: a wrong word for ERASE asked again, Enter cancels" '[ "$rc" = 1 ] && grep -q "type ERASE exactly" "$out" && grep -q "NOT CONFIRMED" "$out" && [ -f "$tmp/state3/vpc" ]'
STATE="$tmp/state3" run 0 --action delete --name F --yes

reset_calls; run 1 --action create --name D --ssh-from 203.0.113.7/32
check "create without --yes and no terminal: NOT CONFIRMED, nothing made" '[ "$rc" = 1 ] && grep -q "NOT CONFIRMED" "$out" && [ "$(calls " create-| run-instances| import-key")" = 0 ]'

reset_calls; run 0 "${create[@]}"
check "create: CREATED" '[ "$rc" = 0 ] && grep -q "^Status:     CREATED (server D, eu-north-1)" "$out"'
check "create: VPC, gateway, subnet, routes, group, key, instance made" '[ "$(calls "create-vpc|create-internet-gateway|create-subnet|create-route-table|create-security-group|import-key-pair|run-instances")" = 7 ]'
check "create: the instance is launched last" '[ "$(tail -n 4 "$tmp/state/calls" | grep -c run-instances)" = 1 ] || [ "$(grep -n run-instances "$tmp/state/calls" | cut -d: -f1)" -gt "$(grep -n import-key-pair "$tmp/state/calls" | cut -d: -f1)" ]'
check "create: SSH from two addresses, 443 and 8443 from two each" '[ "$(grep -c "^22 " "$tmp/state/rules")" = 2 ] && grep -q "^22 198.51.100.9/32" "$tmp/state/rules" && [ "$(grep -c -E "^(443|8443) " "$tmp/state/rules")" = 4 ]'
D="$tmp/inst/server-d"
check "create: own key made in the folder, private part 600, folder 700, the .pub imported" '[ -f "$D/keys/id_ed25519" ] && [ "$(stat -f %Lp "$D/keys/id_ed25519" 2>/dev/null || stat -c %a "$D/keys/id_ed25519")" = 600 ] && [ "$(stat -f %Lp "$D" 2>/dev/null || stat -c %a "$D")" = 700 ] && [ "$(stat -f %Lp "$D/keys" 2>/dev/null || stat -c %a "$D/keys")" = 700 ] && grep import-key-pair "$tmp/state/calls" | grep -q "fileb://$D/keys/id_ed25519.pub"'
check "create: no private key in the log" '! grep -q "PRIVATE KEY" "$logf"'
check "create: ssh_config on the address, root, own key, host key pinned to the name" 'grep -q "HostName 198.51.100.10" "$D/ssh_config" && grep -q "User root" "$D/ssh_config" && grep -q "HostKeyAlias server-d" "$D/ssh_config" && grep -q "IdentityFile $D/keys/id_ed25519" "$D/ssh_config"'
check "create: root may log in with the key (cloud-init disable_root false)" 'grep -A 2 run-instances "$tmp/state/calls" | grep -q "^disable_root: false"'
check "create: the key is encrypted; the folder passphrase (600, 40 characters) opens it" '! ssh-keygen -y -P "" -f "$D/keys/id_ed25519" > /dev/null 2>&1 && ssh-keygen -y -P "$(cat "$D/keys/passphrase")" -f "$D/keys/id_ed25519" > /dev/null 2>&1 && [ "$(stat -f %Lp "$D/keys/passphrase" 2>/dev/null || stat -c %a "$D/keys/passphrase")" = 600 ] && [ "$(tr -d "\n" < "$D/keys/passphrase" | wc -c | tr -d " ")" = 40 ]'
check "create: the passphrase went to the Keychain via ssh-add, the helper removed" 'grep -q -- "--apple-use-keychain $D/keys/id_ed25519" "$tmp/ssh-add.calls" && cmp -s "$tmp/ssh-add.got" "$D/keys/passphrase" && ! ls "$D"/keys/.askpass.* > /dev/null 2>&1 && grep -q " keychain-added" "$D/state/events.log"'
check "create: ssh uses the Keychain (ssh_config)" 'grep -q "UseKeychain yes" "$D/ssh_config" && grep -q "IgnoreUnknown UseKeychain" "$D/ssh_config"'
check "create: the passphrase never in the log" '! grep -q -F "$(cat "$D/keys/passphrase")" "$logf"'
check "create: the disk encrypted, asked and read back" 'grep run-instances "$tmp/state/calls" | grep -q "Encrypted=true" && grep -q "disk       encrypted" "$out" && grep -q "^DISK_ENCRYPTED=yes$" "$D/state/state.env"'
check "create: login test named in the next steps" 'grep -q "mac/login-test.sh --name D" "$out"'
check "create: AWS sees no internal name (tags, names, descriptions, key name)" '! sed -e "s#fileb://[^ ]*##" -e "s#/aws/service/canonical/ubuntu/server/##" "$tmp/state/calls" | grep -q -i -E "vpn|ninja|server" && grep -q -E "Tags=\[\{Key=nin,Value=nin-[0-9]+\},\{Key=Name,Value=nin-[0-9]+-vpc\}\]" "$tmp/state/calls"'
check "create: the uploaded public key says only its number" '[ "$(cut -d" " -f3 "$D/keys/id_ed25519.pub")" = "$(sed -n "s/^NIN=//p" "$D/state/state.env")" ]'
check "create: numbers are unique across instances" '[ "$(cat "$tmp"/inst/*/state/state.env | grep -c "^NIN=nin-[0-9][0-9]*$")" = "$(cat "$tmp"/inst/*/state/state.env | grep "^NIN=" | sort -u | wc -l | tr -d " ")" ]'
check "create: the disk's KMS key shown without the account number" '! grep -q "000000000000" "$logf" && grep -q "kms:eu-north-1:...0000:key/" "$logf"'
check "layout: keys, state and logs in their own folders, nothing else at the top but ssh_config" '[ "$(cd "$D" && ls -A | sort | tr "\n" " ")" = "keys logs ssh_config state " ] && ls "$D"/logs/EVIDENCE-aws-create-* > /dev/null && [ -f "$D/state/state.env" ] && [ -f "$D/keys/passphrase" ]'
check "layout: ssh_config points into keys/" 'grep -q "IdentityFile $D/keys/id_ed25519" "$D/ssh_config" && grep -q "UserKnownHostsFile $D/keys/known_hosts" "$D/ssh_config"'
check "layout: the next steps name the keys/ and logs/ paths" 'grep -q -- "--key $D/keys/id_ed25519 --known-hosts $D/keys/known_hosts --log-dir $D/logs" "$out"'
check "create: lifecycle markers" 'grep -q " key-made" "$D/state/events.log" && grep -q " created i-0aa spec=stockholm-t3micro" "$D/state/events.log" && grep -q "^STATUS=active$" "$D/state/state.env"'
check "create: state.env and the address recorded" 'grep -q "^REGION=eu-north-1$" "$tmp/inst/server-d/state/state.env" && grep -q " 198.51.100.10$" "$tmp/inst/server-d/state/addresses.log"'
check "create: account masked, no key in the log" 'grep -q "account ...9012" "$logf" && ! grep -q -E "123456789012|AKIAEXAMPLE|secretSECRET" "$logf"'
check "create: t3.micro, 10 GiB gp3, Ubuntu image, stop on shutdown" 'grep run-instances "$tmp/state/calls" | grep -q -- "--instance-type t3.micro" && grep run-instances "$tmp/state/calls" | grep -q "VolumeSize=10,VolumeType=gp3" && grep -q "ubuntu/server/24.04/stable/current/amd64" "$tmp/state/calls" && grep run-instances "$tmp/state/calls" | grep -q "shutdown-behavior stop"'

printf '%s\n' "snapshot snap-gone" "volume vol-ghost" "snapshot snap-kept" > "$tmp/state/tag-extra"   # two tags outlive their resources
printf 'completed\tCreated by test\n' > "$tmp/state/res-snap-kept"
run 0 --action list
check "list: each tagged resource with its real state; a tag whose resource is gone says so" '[ "$rc" = 0 ] && grep -q -E "snapshot +snap-gone +not found \(tag only\)" "$out" && grep -q -E "volume +vol-ghost +not found \(tag only\)" "$out" && grep -q -E "snapshot +snap-kept +completed \(Created by test\)" "$out" && grep -q -E "instance +i-0aa +running" "$out"'
check "list: the count separates tags from existing resources" 'grep -q "^Status:     LISTED (8 tagged, 6 exist)" "$out"'
rm -f "$tmp/state/tag-extra" "$tmp/state/res-snap-kept"
run 0 --action list; check "list: every resource of the instance by number, once" '[ "$rc" = 0 ] && grep -q "LISTED (5 tagged, 5 exist)" "$out" && grep -q -E "nin-[0-9]+ +eu-north-1 +instance +i-0aa" "$out"'
reset_calls; run 0 "${create[@]}"
check "create again: nothing made" '[ "$rc" = 0 ] && [ "$(calls " create-vpc| create-subnet| create-security-group| import-key| run-instances| authorize-")" = 0 ]'

reset_calls; run 0 --action allow --name D --allow "192.0.2.0/24"
check "allow: the new address added on both VPN ports, nothing removed" '[ "$rc" = 0 ] && [ "$(calls authorize-)" = 2 ] && [ "$(calls revoke-)" = 0 ] && grep -q "^443 198.51.100.0/24" "$tmp/state/rules" && [ "$(grep -c " 192.0.2.0/24 " "$tmp/state/rules")" = 2 ] && grep -q "nothing removed" "$out"'
check "allow: the lists grow (old and new kept), SSH untouched" 'grep -q "^22 203.0.113.7/32" "$tmp/state/rules" && grep -q "^ALLOW=203.0.113.7/32 198.51.100.0/24 192.0.2.0/24$" "$D/state/state.env" && grep -q "^SSH_FROM=203.0.113.7/32 198.51.100.9/32$" "$D/state/state.env"'
reset_calls; run 0 --action allow --name D --allow "192.0.2.0/24"
check "allow again with the same address: exists, nothing added or removed" '[ "$rc" = 0 ] && [ "$(calls "authorize-|revoke-")" = 0 ] && grep -q "port 443 from 192.0.2.0/24: exists" "$out"'
# Rules anyone else added are never touched (2026-12-22: a user's SSH rule was removed, L93).
echo "22 192.0.2.77/32 sgr-user1" >> "$tmp/state/rules"            # added by hand, no description
echo "22 192.0.2.78/32 sgr-user2 nin:in" >> "$tmp/state/rules"     # by hand, carrying the tool's description
reset_calls; run 0 --action allow --name D --ssh-from "203.0.113.50/32"
check "rules: hand-made rules kept, with or without the tool's description; only the new address added" '[ "$rc" = 0 ] && grep -q "sgr-user1" "$tmp/state/rules" && grep -q "sgr-user2" "$tmp/state/rules" && [ "$(calls revoke-)" = 0 ] && [ "$(calls authorize-)" = 1 ] && grep -q "^22 203.0.113.50/32" "$tmp/state/rules"'
check "rules: the ids of the rules the tool made are recorded in state.env" '[ "$(sed -n "s/^RULES=//p" "$D/state/state.env" | wc -w | tr -d " ")" -ge 6 ]'
check "rules: allow and create never call revoke (only ports does, for its one address)" '[ "$(grep -c "revoke-security-group-ingress" "$root/aws/lib-aws.sh")" = 1 ] && ! grep -q "revoke-security-group-ingress" "$root/aws/aws-server-steps.sh" && sed -n "/^aws_ports_add()/,/^}/p" "$root/aws/lib-aws.sh" | grep -q -v revoke'
grep -v -E "sgr-user[12]| 203.0.113.50/32 " "$tmp/state/rules" > "$tmp/state/rules.t"; mv "$tmp/state/rules.t" "$tmp/state/rules"
# ports: for one address exactly the listed ports; its other rules go (also hand-made ones), other addresses untouched.
echo "3389 203.0.113.7/32 sgr-hand3389" >> "$tmp/state/rules"     # the same address on another port, added by hand
reset_calls; run 1 --action ports --name D --ip 203.0.113.7/32 --ports "443 8080"
check "ports without --yes and no terminal: the plan shown, NOT CONFIRMED, nothing changed" '[ "$rc" = 1 ] && grep -q "NOT CONFIRMED" "$out" && grep -q "port 22 from 203.0.113.7/32: would remove" "$out" && [ "$(calls "authorize-|revoke-")" = 0 ]'
reset_calls; run 0 --action ports --name D --ip 203.0.113.7/32 --ports "443 8080" --yes
check "ports: listed ports kept or added, every other port of that address removed" '[ "$rc" = 0 ] && grep -q "^443 203.0.113.7/32 " "$tmp/state/rules" && grep -q "^8080 203.0.113.7/32 " "$tmp/state/rules" && ! grep -q -E "^(22|8443|3389) 203.0.113.7/32 " "$tmp/state/rules" && [ "$(calls revoke-)" = 3 ] && [ "$(calls authorize-)" = 1 ]'
check "ports: other addresses untouched" 'grep -q "^443 198.51.100.0/24 " "$tmp/state/rules" && grep -q "^22 198.51.100.9/32 " "$tmp/state/rules"'
check "ports: state lists follow (no SSH from it any more, still a VPN address)" '! grep -q "^SSH_FROM=.*203.0.113.7/32" "$D/state/state.env" && grep -q "^ALLOW=.*203.0.113.7/32" "$D/state/state.env"'
reset_calls; run 0 --action ports --name D --ip 203.0.113.7/32 --ports "8080 443"
check "ports again with the same set: nothing to change, no question" '[ "$rc" = 0 ] && [ "$(calls "authorize-|revoke-")" = 0 ] && grep -q "nothing to change" "$out"'
run 2 --action ports --name D --ip 203.0.113.7/32 --ports "443 99999"; check "ports: a bad port number refused, exit 2" '[ "$rc" = 2 ]'
run 2 --action ports --name D --ip "203.0.113.7/32 198.51.100.9/32" --ports "443"; check "ports: one address only, exit 2" '[ "$rc" = 2 ]'
reset_calls; run 0 --action ports --name D --ip 203.0.113.7/32 --ports "22 443 8443" --yes
check "ports: restore the address for the tests after" '[ "$rc" = 0 ] && grep -q "^22 203.0.113.7/32 " "$tmp/state/rules" && ! grep -q "^8080 203.0.113.7/32 " "$tmp/state/rules"'
run 0 --action stop --name D; check "stop: STOPPED" '[ "$rc" = 0 ] && grep -q "^Status:     STOPPED" "$out"'
run 0 --action start --name D
check "stop/start: markers, ssh_config follows the new address" 'grep -q " stopped$" "$D/state/events.log" && grep -q " started 198.51.100.11$" "$D/state/events.log" && grep -q "HostName 198.51.100.11" "$D/ssh_config"'
check "start: new address, logged, router command shown" '[ "$rc" = 0 ] && grep -q "NEW ADDRESS (was 198.51.100.10)" "$out" && grep -q -- "--replace 198.51.100.11" "$out" && [ "$(wc -l < "$tmp/inst/server-d/state/addresses.log")" -eq 2 ]'
run 0 --action status --name D; check "status: SHOWN with state and rules" '[ "$rc" = 0 ] && grep -q "running" "$out" && grep -q "rule 443" "$out"'

# A folder from before the layout (everything at one level, as server D1 had) is moved into place by the next action.
M="$tmp/inst/server-d"; for f in keys/id_ed25519 keys/id_ed25519.pub keys/passphrase state/state.env state/events.log state/addresses.log; do [ -f "$M/$f" ] && mv "$M/$f" "$M/"; done
mv "$M"/logs/EVIDENCE-* "$M/"; rmdir "$M/keys" "$M/state" "$M/logs"; touch "$M/known_hosts" "$M/EVIDENCE-login-D-20261222-000000.txt"; : > "$tmp/ssh-add.calls"
run 0 --action status --name D
check "migration: a flat folder is moved into keys/, state/, logs/" '[ "$rc" = 0 ] && [ "$(cd "$M" && ls -A | sort | tr "\n" " ")" = "keys logs ssh_config state " ] && [ -f "$M/keys/id_ed25519" ] && [ -f "$M/keys/known_hosts" ] && [ -f "$M/state/state.env" ] && [ -f "$M/logs/EVIDENCE-login-D-20261222-000000.txt" ] && grep -q " layout-migrated" "$M/state/events.log"'
check "migration: the Keychain entry moves with the key (old path removed, new path added)" 'grep -q -- "--apple-use-keychain -d $M/id_ed25519" "$tmp/ssh-add.calls" && grep -q -- "--apple-use-keychain $M/keys/id_ed25519$" "$tmp/ssh-add.calls" && grep -q "IdentityFile $M/keys/id_ed25519" "$M/ssh_config"'
run 0 --action status --name D; check "migration: a second run changes nothing" '[ "$(grep -c " layout-migrated" "$M/state/events.log")" = 1 ]'
reset_calls; run 0 --action delete --name D --yes
check "delete: DELETED, nothing left" '[ "$rc" = 0 ] && grep -q "^Status:     DELETED" "$out" && [ ! -f "$tmp/state/vpc" ] && [ ! -f "$tmp/state/sg" ] && [ ! -f "$tmp/state/igw" ] && [ ! -f "$tmp/state/key" ]'
at() { grep -n -- "ec2 $1" "$tmp/state/calls" | head -n 1 | cut -d: -f1; }
check "delete: terminated before the group, detached before the gateway, subnet before the VPC" '[ "$(at terminate-instances)" -lt "$(at delete-security-group)" ] && [ "$(at detach-internet-gateway)" -lt "$(at delete-internet-gateway)" ] && [ "$(at delete-subnet)" -lt "$(at delete-vpc)" ]'
check "delete: the key out of the Keychain, the passphrase file gone" 'grep -q -- "--apple-use-keychain -d $D/keys/id_ed25519" "$tmp/ssh-add.calls" && [ ! -e "$D/keys/passphrase" ]'
check "delete: the folder stays as the record, without the key" '[ -f "$D/state/addresses.log" ] && [ ! -e "$D/keys/id_ed25519" ] && [ ! -e "$D/keys/id_ed25519.pub" ] && [ ! -e "$D/ssh_config" ] && grep -q " deleted$" "$D/state/events.log" && grep -q "^STATUS=deleted$" "$D/state/state.env"'
mv "$D/state/state.env" "$D/state/state.env.keep"; echo vpn-server-d > "$tmp/state/key"   # a key pair left in AWS
run 1 "${create[@]}"; check "a key pair in AWS without its private key here: REFUSED" '[ "$rc" = 1 ] && grep -q "REFUSED (the key pair nin-[0-9]* is in AWS, but its private key" "$out"'
rm -f "$tmp/state/key" "$tmp/state/vpc" "$tmp/state/igw" "$tmp/state/igw-att" "$tmp/state/subnet" "$tmp/state/rtb" "$tmp/state/assoc" "$tmp/state/route" "$tmp/state/sg" "$tmp/state/rules"; mv "$D/state/state.env.keep" "$D/state/state.env"

rm -f "$tmp/state/inst" "$tmp/state/state" "$tmp/state/ip-n"; run 0 "${create[@]}"
run 1 --action erase-all; check "erase-all without ERASE: NOT CONFIRMED, nothing deleted" '[ "$rc" = 1 ] && [ -f "$tmp/state/vpc" ]'
run 0 --action erase-all --confirm ERASE
check "erase-all: ERASED, nothing left, local key gone too" '[ "$rc" = 0 ] && grep -q "^Status:     ERASED" "$out" && [ ! -f "$tmp/state/vpc" ] && [ ! -f "$tmp/state/key" ] && [ "$(cat "$tmp/state/state")" = terminated ] && [ ! -e "$D/keys/id_ed25519" ] && grep -q " erased$" "$D/state/events.log"'
run 0 --action erase-all --confirm ERASE; check "erase-all again: NOTHING TO ERASE" 'grep -q "NOTHING TO ERASE" "$out"'
! grep -q "aws-stub: unknown call" "$tmp/out" && ok "no unknown AWS call" || bad "an unknown AWS call"

if [ "$fails" -eq 0 ]; then echo "ALL PASSED"; else echo "$fails FAILED"; exit 1; fi
