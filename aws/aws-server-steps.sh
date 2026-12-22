#!/usr/bin/env bash
# aws-server-steps.sh v1.3 - the actions of aws/aws-server.sh (sourced by it, not run): create, start, stop, status,
# allow, delete, erase-all. Every AWS call goes through awsc (lib-aws.sh) with the region set per instance.
# No test of its own: covered by tools/test/test-aws-server.sh (stub aws).
# shellcheck disable=SC2154,SC2015,SC2016,SC2086  # name, tag, dir, region, ... are set by aws/aws-server.sh; in A && echo || B the
# echo never fails; the backticks are JMESPath literals for the AWS CLI, not shell

begin() {   # LOGDIR: one evidence log per action, in the instance's folder (erase-all: the instances folder)
  mkdir -p "$1/logs" || { echo "error: cannot create $1/logs" >&2; exit 2; }
  log="$1/logs/EVIDENCE-aws-$action-$(date -u +%Y%m%d-%H%M%S).txt"
  exec > >(tee "$log") 2>&1
  echo "==== EVIDENCE ===="
  echo "Script:     aws/aws-server.sh v1.0  ($action${name:+, server $name})"
  echo "Time:       $(date -u +%Y-%m-%dT%H:%M:%SZ) UTC"
  echo "$P_SUMMARY"
  case "$action" in create|allow) echo "Values used: --ssh-from=$ssh_from --allow=$allow" ;; esac   # after any re-asking
}
end() { echo; echo "Status:     $1"; echo "==== END ===="; echo "LOG: $log"; exit "$2"; }
fail() { echo "  FAILED: $*"; end "FAILED ($1)" 1; }
sec() { printf '\n---- %s ----\n' "$1"; }
ask_yes() {   # QUESTION -> 0 when confirmed: --yes, or y on the terminal
  [ "$yes" = 1 ] && return 0
  [ "$tty" = 1 ] || { echo "  not confirmed: no terminal (use --yes)"; return 1; }
  local r
  while :; do
    r=$(aws_ask "$1 [y/N] ") || return 1
    case "$r" in y|Y|yes) return 0 ;; ""|n|N|no) return 1 ;; esac
    echo "  answer y or n (Enter: n)" >&2
  done
}
state_get() {   # KEY -> its value in state.env (KEY=VALUE lines, never sourced)
  [ -f "$dir/state/state.env" ] && sed -n "s/^$1=//p" "$dir/state/state.env" | tail -n 1
}
state_put() {   # KEY=VALUE... -> state.env, replaced whole (a temporary file moved over it)
  local t="$dir/state/state.env.new.$$" kv k
  mkdir -p "$dir/state" || fail "create $dir/state"
  [ -f "$dir/state/state.env" ] && cp "$dir/state/state.env" "$t" || : > "$t"
  for kv in "$@"; do k="${kv%%=*}"; grep -v "^$k=" "$t" > "$t.2" || true; echo "$kv" >> "$t.2"; mv -f "$t.2" "$t"; done
  mv -f "$t" "$dir/state/state.env"
}
use_region() {   # the region and, but for create, the instance's number (what AWS knows it by)
  AWS_REGION="$(state_get REGION)"; AWS_REGION="${AWS_REGION:-${SPEC_REGION:-}}"
  [ -n "$AWS_REGION" ] || end "UNKNOWN SERVER ($name: no $dir/state/state.env; create it first)" 1
  nin="$(state_get NIN)"
  [ "$action" = create ] || [ -n "$nin" ] || end "UNKNOWN SERVER ($name: no number in $dir/state/state.env)" 1
}
vpn_ports() { local p; p="$(state_get VPN_PORTS)"; printf '%s' "${p:-$AWS_VPN_PORTS}"; }
ssh_port() { local p; p="$(state_get SSH_PORT)"; printf '%s' "${p:-22}"; }
choose_spec() {   # sets SPEC_* from aws/specs/<spec>.json: --spec, the one there is, or the user's choice
  local list n pick f k v
  list=$(python3 -I "$here/spec.py" list "$sdir") || exit 2
  n=$(printf '%s\n' "$list" | grep -c .)
  if [ -n "$spec" ]; then pick="$spec"
  elif [ "$tty" = 1 ]; then
    echo "Server specifications in $sdir:"; printf '%s\n' "$list" | awk -F'\t' '{printf "  %d) %s: %s\n", NR, $1, $2}'
    while :; do
      k=$(aws_ask "Choose 1-$n$([ "$n" = 1 ] && echo " (Enter: 1)"): ") || { echo "error: no more input" >&2; exit 2; }
      k="${k:-1}"; [[ "$k" =~ ^[0-9]+$ ]] && [ "$k" -ge 1 ] && [ "$k" -le "$n" ] && break
      echo "  not valid: '$k' (a number from 1 to $n)" >&2
    done
    pick=$(printf '%s\n' "$list" | awk -F'\t' -v k="$k" 'NR == k {print $1}')
  elif [ "$n" = 1 ]; then pick=$(printf '%s\n' "$list" | cut -f1)
  else echo "error: $n specifications in $sdir: name one with --spec" >&2; exit 2; fi
  f="$sdir/$pick.json"; [ -n "$pick" ] && [ -f "$f" ] || { echo "error: no specification '$pick' in $sdir" >&2; exit 2; }
  while IFS='=' read -r k v; do printf -v "SPEC_$k" '%s' "$v"; done < <(python3 -I "$here/spec.py" show "$f" || echo "FAILED=1")
  [ -z "${SPEC_FAILED:-}" ] || exit 2
  SPEC_NAME="$pick"
}
union() { printf '%s\n' $1 $2 | awk 'NF && !seen[$0]++' | tr '\n' ' ' | sed 's/ $//'; }   # two address lists, order kept, no repeats (split on purpose)
filt() { echo "Name=tag:$AWS_NIN_KEY,Values=${1:-$nin}"; }
tagspec() { echo "ResourceType=$1,Tags=[{Key=$AWS_NIN_KEY,Value=$nin},{Key=Name,Value=$nin-$2}]"; }   # neutral: the number only
nin_assign() {   # the instance's number: kept while it lives; a new one (also after delete) is 1 + the highest ever used
  nin="$(state_get NIN)"; [ -n "$nin" ] && [ "$(state_get STATUS)" != deleted ] && return 0
  local top=0 n f
  for f in "$idir"/*/state/state.env; do [ -f "$f" ] || continue; n=$(sed -n 's/^NIN=nin-//p' "$f" | tail -n 1); [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -gt "$top" ] && top="$n"; done
  nin="nin-$((top + 1))"
}
one() { local v; v=$(awsc "$@" --output text) || return 1; [ "$v" = None ] && v=""; printf '%s' "${v%%[[:space:]]*}"; }
instance_id() { one ec2 describe-instances --filters "$(filt)" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId'; }
account() {
  local a; a=$(awsc sts get-caller-identity --query Account --output text 2>&1) || fail "the keys in aws.env are not accepted: $a"
  echo "  account ...${a: -4} (a personal account: never the employer's)"
}
event() { mkdir -p "$dir/state"; echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $*" >> "$dir/state/events.log"; }   # the lifecycle markers
key_make() {   # the instance's own SSH key, encrypted with a random passphrase (folder copy + Keychain); AWS gets the .pub
  local pp
  mkdir -p "$dir/keys" && chmod 700 "$dir" "$dir/keys" || fail "create $dir/keys"
  if [ -f "$dir/keys/id_ed25519" ]; then echo "  key        exists on disk ($dir/keys/id_ed25519)"; return 0; fi
  pp=$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom 2>/dev/null | head -c 40)
  [ "${#pp}" = 40 ] || fail "make a passphrase"
  ( umask 077; printf '%s\n' "$pp" > "$dir/keys/passphrase" ) || fail "store the passphrase"
  ssh-keygen -q -t ed25519 -N "$pp" -C "$nin" -f "$dir/keys/id_ed25519" || fail "make the SSH key"
  chmod 600 "$dir/keys/id_ed25519"; event key-made
  echo "  key        made $dir/keys/id_ed25519, encrypted; its passphrase: $dir/keys/passphrase (600, for recovery)"
  keychain_add
}
keychain_add() {   # the key into ssh-agent and its passphrase into the macOS Keychain, read from the folder copy
  local ap="$dir/keys/.askpass.$$"
  printf '#!/bin/sh\ncat "%s"\n' "$dir/keys/passphrase" > "$ap" && chmod 700 "$ap"
  if SSH_ASKPASS="$ap" SSH_ASKPASS_REQUIRE=force DISPLAY="${DISPLAY:-:0}" ssh-add --apple-use-keychain "$dir/keys/id_ed25519" < /dev/null > /dev/null 2>&1; then
    event keychain-added; echo "  keychain   passphrase stored (ssh and the scripts use the key without asking)"
  else echo "  WARNING: the Keychain did not take the passphrase; ssh will ask for it (it is in $dir/keys/passphrase)"; fi
  rm -f -- "$ap"
}
ssh_config_write() {   # IP: an ssh_config on the current address; the host key pinned to the name, not the address
  local t="$dir/ssh_config.new.$$"
  cat > "$t" <<CFG
# made by aws/aws-server.sh: ssh -F $dir/ssh_config $tag
Host $tag
  HostName $1
  User root
  Port $(ssh_port)
  IdentityFile $dir/keys/id_ed25519
  IdentitiesOnly yes
  UserKnownHostsFile $dir/keys/known_hosts
  HostKeyAlias $tag
  IgnoreUnknown UseKeychain
  UseKeychain yes
  AddKeysToAgent yes
CFG
  mv -f "$t" "$dir/ssh_config"
}
layout_migrate() {   # a folder from before the layout (all files at one level) moved into keys/, state/, logs/; once
  local f moved=0
  [ -d "$dir" ] || return 0
  for f in state.env events.log addresses.log; do [ -f "$dir/$f" ] && { mkdir -p "$dir/state"; mv -f -- "$dir/$f" "$dir/state/$f"; moved=1; }; done
  if [ -f "$dir/id_ed25519" ]; then   # the Keychain knows the passphrase by the key's path: remove it there, add it again
    ssh-add --apple-use-keychain -d "$dir/id_ed25519" > /dev/null 2>&1 || true   # never added: nothing to remove
    mkdir -p "$dir/keys" && chmod 700 "$dir/keys"
    for f in id_ed25519 id_ed25519.pub passphrase; do [ -f "$dir/$f" ] && mv -f -- "$dir/$f" "$dir/keys/$f"; done
    [ -f "$dir/keys/passphrase" ] && keychain_add > /dev/null; moved=1
  fi
  [ -f "$dir/known_hosts" ] && { mkdir -p "$dir/keys"; mv -f -- "$dir/known_hosts" "$dir/keys/known_hosts"; moved=1; }
  for f in "$dir"/EVIDENCE-*; do [ -f "$f" ] && { mkdir -p "$dir/logs"; mv -f -- "$f" "$dir/logs/"; moved=1; }; done
  [ "$moved" = 1 ] || return 0
  [ ! -f "$dir/ssh_config" ] || ssh_config_write "$(tail -n 1 "$dir/state/addresses.log" 2>/dev/null | awk '{print $2}')"
  event layout-migrated; echo "  $dir: moved into keys/, state/ and logs/" >&2
}
key_forget() {   # the key out of the agent and the Keychain, then its files (with the instance: the user, 2026-12-22)
  [ ! -f "$dir/keys/id_ed25519" ] || { ssh-add --apple-use-keychain -d "$dir/keys/id_ed25519" > /dev/null 2>&1 || true; event keychain-removed; }   # not added: nothing to remove
  rm -f -- "$dir/keys/id_ed25519" "$dir/keys/id_ed25519.pub" "$dir/keys/passphrase" "$dir/ssh_config" "$dir/keys/known_hosts"
  echo "  key files removed from $dir"
}
record_address() {   # -> prints the public address, appends it to addresses.log when new, keeps ssh_config on it
  local ip last; ip=$(one ec2 describe-instances --instance-ids "$1" --query 'Reservations[0].Instances[0].PublicIpAddress') || fail "read the address"
  echo "  public address: ${ip:-none}"
  [ -n "$ip" ] || return 0
  last=$(tail -n 1 "$dir/state/addresses.log" 2>/dev/null | awk '{print $2}')
  [ "$ip" = "$last" ] || echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $ip" >> "$dir/state/addresses.log"
  [ ! -f "$dir/keys/id_ed25519" ] || ssh_config_write "$ip"
  if [ -n "$last" ] && [ "$ip" != "$last" ]; then
    echo "  NEW ADDRESS (was $last). Each router:"
    echo "    bash mac/run-on-router.sh --router 10.77.0.1 --script router/podkop-host.sh -- --replace $ip"
  fi
}

ensure() {   # KIND LABEL FIND-ARGS (for one) -- CREATE-CMD: prints the id (messages on stderr); makes it when the find finds none
  local kind="$1" label="$2" id; shift 2
  local find=() ; while [ "$1" != -- ]; do find+=("$1"); shift; done; shift
  id=$(one "${find[@]}") || { echo "  FAILED: describe $kind" >&2; return 1; }
  if [ -n "$id" ]; then printf '  %-10s exists %s\n' "$label" "$id" >&2; printf '%s' "$id"; return 0; fi
  id=$("$@") && [ -n "$id" ] || { echo "  FAILED: create $kind" >&2; return 1; }
  printf '  %-10s made %s\n' "$label" "$id" >&2; printf '%s' "$id"
}
do_create() {
  begin "$dir"; use_region
  if [ -n "$(state_get SPEC)" ] && [ "$(state_get SPEC)" != "$SPEC_NAME" ]; then end "REFUSED (server $name was made from spec $(state_get SPEC); delete it first to use $SPEC_NAME)" 1; fi
  sec Account; account
  echo "  spec $SPEC_NAME: $SPEC_DESCRIPTION"
  echo "  plan: server $name in $AWS_REGION${SPEC_ZONE}, $SPEC_TYPE, $SPEC_DISK GiB $SPEC_DISK_TYPE; network $SPEC_VPC_CIDR"
  echo "        SSH (port $SPEC_SSH_PORT) from $ssh_from; VPN ports $SPEC_VPN_PORTS from: ${allow:-nobody}"
  ask_yes "Create (or complete) server $name from spec $SPEC_NAME?" || end "NOT CONFIRMED" 1
  AWS_OWN_RULES="$(state_get RULES)"
  nin_assign
  state_put "NAME=$name" "NIN=$nin" "SPEC=$SPEC_NAME" "REGION=$AWS_REGION" "TYPE=$SPEC_TYPE" "DISK=$SPEC_DISK" "SSH_PORT=$SPEC_SSH_PORT" "VPN_PORTS=$SPEC_VPN_PORTS" \
    "SSH_FROM=$(union "$(state_get SSH_FROM)" "$ssh_from")" "ALLOW=$(union "$(state_get ALLOW)" "$allow")"
  sec Network
  vpc=$(ensure vpc vpc ec2 describe-vpcs --filters "$(filt)" --query 'Vpcs[].VpcId' -- \
        one ec2 create-vpc --cidr-block "$SPEC_VPC_CIDR" --tag-specifications "$(tagspec vpc vpc)" --query Vpc.VpcId) || fail "the network piece above"
  igw=$(ensure igw gateway ec2 describe-internet-gateways --filters "$(filt)" --query 'InternetGateways[].InternetGatewayId' -- \
        one ec2 create-internet-gateway --tag-specifications "$(tagspec internet-gateway igw)" --query InternetGateway.InternetGatewayId) || fail "the network piece above"
  [ -n "$(one ec2 describe-internet-gateways --internet-gateway-ids "$igw" --query 'InternetGateways[0].Attachments[0].VpcId')" ] \
    || awsc ec2 attach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$vpc" > /dev/null || fail "attach the gateway"
  subnet=$(ensure subnet subnet ec2 describe-subnets --filters "$(filt)" --query 'Subnets[].SubnetId' -- \
        one ec2 create-subnet --vpc-id "$vpc" --cidr-block "$SPEC_SUBNET_CIDR" --availability-zone "${AWS_REGION}${SPEC_ZONE}" --tag-specifications "$(tagspec subnet subnet)" --query Subnet.SubnetId) || fail "the network piece above"
  awsc ec2 modify-subnet-attribute --subnet-id "$subnet" --map-public-ip-on-launch > /dev/null || fail "public addresses on the subnet"
  rtb=$(ensure rtb routes ec2 describe-route-tables --filters "$(filt)" --query 'RouteTables[].RouteTableId' -- \
        one ec2 create-route-table --vpc-id "$vpc" --tag-specifications "$(tagspec route-table rtb)" --query RouteTable.RouteTableId) || fail "the network piece above"
  awsc ec2 create-route --route-table-id "$rtb" --destination-cidr-block 0.0.0.0/0 --gateway-id "$igw" > /dev/null 2>&1 || true   # exists after the first run
  [ -n "$(one ec2 describe-route-tables --route-table-ids "$rtb" --query 'RouteTables[0].Associations[0].RouteTableAssociationId')" ] \
    || awsc ec2 associate-route-table --route-table-id "$rtb" --subnet-id "$subnet" > /dev/null || fail "associate the routes"
  create_rest
}
create_rest() {
  sec "Firewall (security group)"
  sg=$(ensure sg group ec2 describe-security-groups --filters "$(filt)" --query 'SecurityGroups[].GroupId' -- \
       one ec2 create-security-group --group-name "$nin" --description "$nin" --vpc-id "$vpc" --tag-specifications "$(tagspec security-group sg)" --query GroupId) || fail "the network piece above"
  aws_ports_add "$sg" "$SPEC_SSH_PORT" "$ssh_from"; r=$?; state_put "RULES=$AWS_OWN_RULES"; [ "$r" = 0 ] || fail "the SSH rule"
  [ -n "$allow" ] || echo "  no VPN address listed: ports $SPEC_VPN_PORTS stay closed to everyone (allow adds them later)"
  aws_ports_add "$sg" "$SPEC_VPN_PORTS" "$allow"; r=$?; state_put "RULES=$AWS_OWN_RULES"; [ "$r" = 0 ] || fail "the VPN port rules"
  sec "SSH key"
  if [ -n "$(one ec2 describe-key-pairs --filters "$(filt)" --query 'KeyPairs[].KeyName' 2>/dev/null)" ]; then
    [ -f "$dir/keys/id_ed25519" ] || end "REFUSED (the key pair $nin is in AWS, but its private key is not in $dir: delete the server and create it again)" 1
    echo "  key        exists $nin"
  else
    key_make
    awsc ec2 import-key-pair --key-name "$nin" --public-key-material "fileb://$dir/keys/id_ed25519.pub" --tag-specifications "$(tagspec key-pair key)" > /dev/null || fail "import the key"
    echo "  key        imported $nin (the public half)"
  fi
  sec Instance
  inst=$(instance_id) || fail "describe instances"
  if [ -z "$inst" ]; then
    ami=$(one ssm get-parameter --name "$SPEC_IMAGE_PARAM" --query Parameter.Value) || fail "the Ubuntu image id"
    dev=$(one ec2 describe-images --image-ids "$ami" --query 'Images[0].RootDeviceName') || fail "the image's root device"
    inst=$(one ec2 run-instances --image-id "$ami" --instance-type "$SPEC_TYPE" --key-name "$nin" --subnet-id "$subnet" --security-group-ids "$sg" \
      --instance-initiated-shutdown-behavior stop --count 1 --block-device-mappings "DeviceName=$dev,Ebs={VolumeSize=$SPEC_DISK,VolumeType=$SPEC_DISK_TYPE,DeleteOnTermination=true,Encrypted=true${SPEC_DISK_KMS:+,KmsKeyId=$SPEC_DISK_KMS}}" \
      --user-data "$(printf '#cloud-config\ndisable_root: false\n')" \
      --tag-specifications "$(tagspec instance vm)" "$(tagspec volume disk)" --query 'Instances[0].InstanceId') || fail "launch"
    echo "  instance   launched $inst ($SPEC_TYPE, $ami)"; event created "$inst" "spec=$SPEC_NAME"
  else echo "  instance   exists $inst"; fi
  awsc ec2 wait instance-running --instance-ids "$inst" || fail "the instance did not reach running"
  disk_check "$inst"
  record_address "$inst"; state_put STATUS=active
  echo "  log in: ssh -F $dir/ssh_config $tag   (root, this instance's own key)"
  echo "  prove key-only login (no password way in): bash mac/login-test.sh --name $name --ip <address above> --password off --key $dir/keys/id_ed25519 --known-hosts $dir/keys/known_hosts --log-dir $dir/logs"
  echo "  next: docs/NEW-SERVER.md from step 3 with this address; setup-server.sh --camouflage <site> (no scan on AWS)"
  end "CREATED (server $name, $AWS_REGION)" 0
}

disk_check() {   # INSTANCE: its disk must be encrypted, read back from AWS (not assumed from the request)
  local r; r=$(awsc ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$1" --query 'Volumes[0].[Encrypted,KmsKeyId]' --output text) || fail "read the disk"
  local key; key=$(printf '%s' "${r#*[[:space:]]}" | sed -E 's/:([0-9]{8})([0-9]{4}):/:...\2:/')   # the account number masked
  case "$r" in True*) echo "  disk       encrypted (KMS key $key)"; state_put DISK_ENCRYPTED=yes ;;
    *) state_put DISK_ENCRYPTED=no; fail "the disk of $1 is NOT encrypted ($r): delete this server" ;; esac
}
do_start() {
  begin "$dir"; use_region; inst=$(instance_id) || fail "describe instances"; [ -n "$inst" ] || end "NO INSTANCE (create it first)" 1
  awsc ec2 start-instances --instance-ids "$inst" > /dev/null || fail "start"
  awsc ec2 wait instance-running --instance-ids "$inst" || fail "did not reach running"
  echo "  $inst running"; record_address "$inst"; event started "$(tail -n 1 "$dir/state/addresses.log" 2>/dev/null | awk '{print $2}')"; state_put STATUS=active; end "STARTED" 0
}
do_stop() {
  begin "$dir"; use_region; inst=$(instance_id) || fail "describe instances"; [ -n "$inst" ] || end "NO INSTANCE" 1
  awsc ec2 stop-instances --instance-ids "$inst" > /dev/null || fail "stop"
  awsc ec2 wait instance-stopped --instance-ids "$inst" || fail "did not stop"
  echo "  $inst stopped: the disk keeps the setup; the next start gives a new address"; event stopped; state_put STATUS=stopped; end "STOPPED" 0
}
do_status() {
  begin "$dir"; use_region; sec "Server $name ($nin, $AWS_REGION)"
  inst=$(instance_id) || fail "describe instances"
  if [ -z "$inst" ]; then echo "  no instance"; else
    awsc ec2 describe-instances --instance-ids "$inst" --query 'Reservations[0].Instances[0].[InstanceId,State.Name,InstanceType,PublicIpAddress,LaunchTime]' --output text | sed 's/^/  /'
    awsc ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$inst" --query 'Volumes[].[VolumeId,Size,Encrypted,KmsKeyId]' --output text | sed 's/^/  disk /'
  fi
  sg=$(one ec2 describe-security-groups --filters "$(filt)" --query 'SecurityGroups[].GroupId') || fail "describe the group"
  [ -z "$sg" ] || awsc ec2 describe-security-group-rules --filters "Name=group-id,Values=$sg" \
    --query 'SecurityGroupRules[?IsEgress==`false`].[FromPort,CidrIpv4,Description]' --output text | sed 's/^/  rule /'
  [ -f "$dir/state/addresses.log" ] && { echo "  addresses so far:"; sed 's/^/    /' "$dir/state/addresses.log"; }
  end "SHOWN" 0
}
do_allow() {
  begin "$dir"; use_region
  sg=$(one ec2 describe-security-groups --filters "$(filt)" --query 'SecurityGroups[].GroupId') || fail "describe the group"
  [ -n "$sg" ] || end "NO SERVER $name" 1
  local s a; s="$ssh_from"; a="$allow"   # only what is to be ADDED (nothing is ever removed)
  if [ "$tty" = 1 ] && [ -z "$allow" ]; then
    echo "  VPN ports admit now: $(state_get ALLOW)" >&2
    a=$(aws_ask "Addresses to add (Enter: none): ") || end "NO INPUT" 1
    while [ -n "$a" ] && ! v_cidrs "$a"; do a=$(aws_ask "Addresses to add (Enter: none): ") || end "NO INPUT" 1; done
  fi
  for c in $s $a; do aws_check_cidr "$c" || end "BAD ADDRESS ($c)" 2; done
  AWS_OWN_RULES="$(state_get RULES)"
  aws_ports_add "$sg" "$(ssh_port)" "$s"; r=$?; state_put "RULES=$AWS_OWN_RULES"; [ "$r" = 0 ] || fail "the SSH rule"
  aws_ports_add "$sg" "$(vpn_ports)" "$a"; r=$?; state_put "RULES=$AWS_OWN_RULES"; [ "$r" = 0 ] || fail "the VPN port rules"
  state_put "SSH_FROM=$(union "$(state_get SSH_FROM)" "$s")" "ALLOW=$(union "$(state_get ALLOW)" "$a")"
  end "ALLOWED (added if missing: SSH from ${s:-none}; VPN ports from ${a:-none}; nothing removed)" 0
}

without() { printf '%s\n' $1 | grep -v -x -F -- "$2" | tr '\n' ' ' | sed 's/ $//'; }   # a list minus one address (split on purpose)
do_ports() {   # one address gets exactly the listed ports; its other rules go (asks first; --yes in scripts)
  begin "$dir"; use_region
  sg=$(one ec2 describe-security-groups --filters "$(filt)" --query 'SecurityGroups[].GroupId') || fail "describe the group"
  [ -n "$sg" ] || end "NO SERVER $name" 1
  AWS_OWN_RULES="$(state_get RULES)"
  sec "Address $ip: exactly ports $portsl"
  aws_ip_ports "$sg" "$ip" "$portsl" 0 || fail "read the rules"
  [ "$AWS_IP_CHANGES" -gt 0 ] || end "UNCHANGED (nothing to change for $ip)" 0
  ask_yes "Apply: $ip gets exactly ports $portsl, as listed above?" || end "NOT CONFIRMED" 1
  aws_ip_ports "$sg" "$ip" "$portsl" 1; r=$?; state_put "RULES=$AWS_OWN_RULES"; [ "$r" = 0 ] || fail "change the rules"
  local s a p; s=$(without "$(state_get SSH_FROM)" "$ip"); a=$(without "$(state_get ALLOW)" "$ip")
  [[ " $portsl " == *" $(ssh_port) "* ]] && s=$(union "$s" "$ip")
  for p in $(vpn_ports); do [[ " $portsl " == *" $p "* ]] && { a=$(union "$a" "$ip"); break; }; done
  state_put "SSH_FROM=$s" "ALLOW=$a"; end "PORTS SET ($ip: $portsl)" 0
}
delete_tag() {   # NUMBER (nin-<n>): the instance and its network, in the order AWS needs; counts what failed
  local tv="$1" bad=0 x id
  for id in $(awsc ec2 describe-instances --filters "$(filt "$tv")" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text); do
    awsc ec2 terminate-instances --instance-ids "$id" > /dev/null && awsc ec2 wait instance-terminated --instance-ids "$id" && echo "  $tv: instance $id terminated" || { echo "  $tv: instance $id FAILED"; bad=$((bad + 1)); }
  done
  for id in $(awsc ec2 describe-key-pairs --filters "$(filt "$tv")" --query 'KeyPairs[].KeyPairId' --output text); do
    awsc ec2 delete-key-pair --key-pair-id "$id" > /dev/null && echo "  $tv: key $id deleted" || { echo "  $tv: key $id FAILED"; bad=$((bad + 1)); }
  done
  for id in $(awsc ec2 describe-route-tables --filters "$(filt "$tv")" --query 'RouteTables[].RouteTableId' --output text); do
    for x in $(awsc ec2 describe-route-tables --route-table-ids "$id" --query 'RouteTables[0].Associations[?!Main].RouteTableAssociationId' --output text); do awsc ec2 disassociate-route-table --association-id "$x" > /dev/null || bad=$((bad + 1)); done
    awsc ec2 delete-route-table --route-table-id "$id" > /dev/null && echo "  $tv: routes $id deleted" || { echo "  $tv: routes $id FAILED"; bad=$((bad + 1)); }
  done
  delete_net "$tv" || bad=$((bad + $?))
  return "$bad"
}
delete_net() {   # NUMBER: subnets, security groups, gateways, VPCs
  local tv="$1" bad=0 id v
  for id in $(awsc ec2 describe-subnets --filters "$(filt "$tv")" --query 'Subnets[].SubnetId' --output text); do awsc ec2 delete-subnet --subnet-id "$id" > /dev/null && echo "  $tv: subnet $id deleted" || { echo "  $tv: subnet $id FAILED"; bad=$((bad + 1)); }; done
  for id in $(awsc ec2 describe-security-groups --filters "$(filt "$tv")" --query 'SecurityGroups[].GroupId' --output text); do awsc ec2 delete-security-group --group-id "$id" > /dev/null && echo "  $tv: group $id deleted" || { echo "  $tv: group $id FAILED"; bad=$((bad + 1)); }; done
  for id in $(awsc ec2 describe-internet-gateways --filters "$(filt "$tv")" --query 'InternetGateways[].InternetGatewayId' --output text); do
    for v in $(awsc ec2 describe-internet-gateways --internet-gateway-ids "$id" --query 'InternetGateways[0].Attachments[].VpcId' --output text); do awsc ec2 detach-internet-gateway --internet-gateway-id "$id" --vpc-id "$v" > /dev/null || bad=$((bad + 1)); done
    awsc ec2 delete-internet-gateway --internet-gateway-id "$id" > /dev/null && echo "  $tv: gateway $id deleted" || { echo "  $tv: gateway $id FAILED"; bad=$((bad + 1)); }
  done
  for id in $(awsc ec2 describe-vpcs --filters "$(filt "$tv")" --query 'Vpcs[].VpcId' --output text); do awsc ec2 delete-vpc --vpc-id "$id" > /dev/null && echo "  $tv: vpc $id deleted" || { echo "  $tv: vpc $id FAILED"; bad=$((bad + 1)); }; done
  return "$bad"
}
do_delete() {
  begin "$dir"; use_region; sec "Delete server $name ($AWS_REGION)"
  ask_yes "Delete server $name and everything made for it?" || end "NOT CONFIRMED" 1
  if delete_tag "$nin"; then key_forget; event deleted; state_put STATUS=deleted; end "DELETED (server $name; its folder stays as the record, without the key)" 0; fi
  end "PARTIAL (some deletes failed: run delete again)" 1
}
known_regions() {   # every region the instance folders and the specs name
  { for f in "$idir"/*/state/state.env; do [ -f "$f" ] && sed -n 's/^REGION=//p' "$f"; done
    for f in "$sdir"/*.json; do [ -f "$f" ] && python3 -I "$here/spec.py" show "$f" | sed -n 's/^REGION=//p'; done; } | sort -u
}
res_state() {   # TYPE ID -> the resource's real state from AWS, "not found (tag only)" when AWS says it is gone
  local out err; err=$(mktemp) || { echo "unknown"; return; }
  case "$1" in
    instance) out=$(awsc ec2 describe-instances --instance-ids "$2" --query 'Reservations[0].Instances[0].State.Name' --output text 2> "$err") ;;
    volume) out=$(awsc ec2 describe-volumes --volume-ids "$2" --query 'Volumes[0].State' --output text 2> "$err") ;;
    snapshot) out=$(awsc ec2 describe-snapshots --snapshot-ids "$2" --query 'Snapshots[0].[State,Description]' --output text 2> "$err") \
                && out="$(printf '%s' "$out" | cut -f1) ($(printf '%s' "$out" | cut -f2-))" ;;
    *) rm -f -- "$err"; echo "-"; return ;;   # network pieces and the key: their tag is checked by delete
  esac
  if [ -s "$err" ] && grep -q "NotFound" "$err"; then out="not found (tag only)"; elif [ -s "$err" ]; then out="unknown ($(head -c 80 "$err" | tr '\n' ' '))"; fi
  rm -f -- "$err"; printf '%s' "${out:-unknown}"
}
do_list() {   # every resource with a nin tag, all regions the tool knows, with its real state; changes nothing
  name=""; begin "$idir"; local r rows="" n=0 live=0 v t id st
  sec "Resources made by this tool (tag $AWS_NIN_KEY), with their state in AWS"
  for r in $(known_regions); do
    AWS_REGION="$r"
    rows=$(awsc ec2 describe-tags --filters "Name=key,Values=$AWS_NIN_KEY" --query 'Tags[].[Value,ResourceType,ResourceId]' --output text) || fail "list the tags in $r"
    [ -n "$rows" ] || continue
    while read -r v t id; do
      [ -n "${id:-}" ] || continue
      st=$(res_state "$t" "$id"); n=$((n + 1)); case "$st" in "not found"*|terminated) ;; *) live=$((live + 1)) ;; esac
      printf '  %-8s %-11s %-18s %-24s %s\n' "$v" "$r" "$t" "$id" "$st"
    done <<< "$(printf '%s\n' "$rows" | sort -t- -k2,2n)"
  done
  [ "$n" -gt 0 ] || echo "  none"
  end "LISTED ($n tagged, $live exist)" 0
}
do_erase_all() {
  name=""; begin "$idir"; local regions r tv bad=0 list=""
  regions=$(known_regions)
  sec "Everything tagged $AWS_NIN_KEY"
  for r in $regions; do
    AWS_REGION="$r"
    for tv in $(awsc ec2 describe-tags --filters "Name=key,Values=$AWS_NIN_KEY" --query 'Tags[].Value' --output text | tr '\t' '\n' | sort -u); do
      echo "  $r: $tv"; list="$list $r:$tv"
    done
  done
  [ -n "$list" ] || end "NOTHING TO ERASE" 0
  if [ "$confirm" != ERASE ]; then
    [ "$tty" = 1 ] || end "NOT CONFIRMED (--confirm ERASE)" 1
    while :; do
      r=$(aws_ask "Type ERASE to delete all of it (Enter cancels): ") || end "NOT CONFIRMED" 1
      [ "$r" = ERASE ] && break; [ -z "$r" ] && end "NOT CONFIRMED" 1
      echo "  type ERASE exactly, in capitals, or press Enter to cancel" >&2
    done
  fi
  for x in $list; do
    AWS_REGION="${x%%:*}"; nin="${x#*:}"; delete_tag "$nin" || { bad=$((bad + $?)); continue; }
    dir=$(grep -l -x "NIN=$nin" "$idir"/*/state/state.env 2>/dev/null | head -n 1); dir="${dir%/state/state.env}"   # its local folder, if any
    [ -n "$dir" ] && [ -d "$dir" ] && { key_forget; event erased; state_put STATUS=deleted; }
  done
  [ "$bad" -eq 0 ] && end "ERASED" 0
  end "PARTIAL ($bad deletes failed: run erase-all again)" 1
}
