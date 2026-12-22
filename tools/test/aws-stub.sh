#!/usr/bin/env bash
# shellcheck disable=SC2016  # the backticks are JMESPath literals in the query text, matched as text
# A fake AWS CLI for tools/test/test-aws-server.sh: answers the calls aws/aws-server.sh makes from a state folder
# ($AWS_STUB_DIR, one file per resource), records every call in $AWS_STUB_DIR/calls and fails on anything it does
# not know (so a new call in the script shows up as a test failure, not as a silent answer).
set -u
S="${AWS_STUB_DIR:?}"; echo "aws $*" >> "$S/calls"
args=" $* "; q=""; prev=""
for a in "$@"; do [ "$prev" = --query ] && q="$a"; prev="$a"; done
has() { case "$args" in *"$1"*) return 0 ;; esac; return 1; }
get() { cat "$S/$1" 2>/dev/null || true; }
put() { printf '%s' "$2" > "$S/$1"; echo "$2"; }
nl() { [ -n "$1" ] && echo "$1" || echo None; }
port_of_query() { printf '%s' "$q" | sed -n 's/.*FromPort==`\([0-9]*\)`.*/\1/p'; }
case "$*" in
  *"sts get-caller-identity"*) echo 123456789012 ;;
  *"ec2 describe-vpcs"*) nl "$(get vpc)" ;;
  *"ec2 create-vpc"*) printf '%s' "$*" | sed -n 's/.*{Key=nin,Value=\([^}]*\)}.*/\1/p' > "$S/nin"; printf '%s' "$*" | sed -n 's/^--region \([^ ]*\).*/\1/p' > "$S/region"; put vpc vpc-0a1 ;;
  *"ec2 describe-internet-gateways"*) if has --internet-gateway-ids; then nl "$(get igw-att)"; else nl "$(get igw)"; fi ;;
  *"ec2 create-internet-gateway"*) put igw igw-0b2 ;;
  *"ec2 attach-internet-gateway"*) put igw-att "$(get vpc)" > /dev/null ;;
  *"ec2 detach-internet-gateway"*) rm -f "$S/igw-att" ;;
  *"ec2 describe-subnets"*) nl "$(get subnet)" ;;
  *"ec2 create-subnet"*) put subnet subnet-0c3 ;;
  *"ec2 modify-subnet-attribute"*) : ;;
  *"ec2 describe-route-tables"*) if has --route-table-ids; then nl "$(get assoc)"; else nl "$(get rtb)"; fi ;;
  *"ec2 create-route-table"*) put rtb rtb-0d4 ;;
  *"ec2 create-route "*) [ -f "$S/route" ] && { echo "RouteAlreadyExists" >&2; exit 254; }; touch "$S/route" ;;
  *"ec2 associate-route-table"*) put assoc rtbassoc-0e5 > /dev/null ;;
  *"ec2 disassociate-route-table"*) rm -f "$S/assoc" ;;
  *"ec2 describe-security-groups"*) nl "$(get sg)" ;;
  *"ec2 create-security-group"*) put sg sg-0f6 ;;
  *"ec2 describe-security-group-rules"*"CidrIpv4=='"*)   # one address, every port: FromPort ToPort protocol id
    c=$(printf '%s' "$q" | sed -n "s/.*CidrIpv4=='\([^']*\)'.*/\1/p"); touch "$S/rules"
    awk -v c="$c" '$2 == c {print $1 "\t" $1 "\ttcp\t" $3}' "$S/rules" ;;
  *"ec2 describe-security-group-rules"*)
    p=$(port_of_query); touch "$S/rules"
    if [ -n "$p" ]; then awk -v p="$p" '$1 == p {d = ($4 == "" ? "None" : $4); print $2 "\t" $3 "\t" d}' "$S/rules" 2>/dev/null   # every rule of the port, as AWS answers
    else awk '{print $1 "\t" $2 "\t" $4}' "$S/rules" 2>/dev/null; fi ;;
  *"ec2 authorize-security-group-ingress"*)
    perm=$(printf '%s' "$*" | sed -n 's/.*--ip-permissions \([^ ]*\).*/\1/p')
    p=$(printf '%s' "$perm" | sed -n 's/.*FromPort=\([0-9]*\),.*/\1/p'); c=$(printf '%s' "$perm" | sed -n 's/.*CidrIp=\([^,]*\),.*/\1/p')
    d=$(printf '%s' "$perm" | sed -n 's/.*Description=\([^}]*\)}.*/\1/p')
    n=$(( $(cat "$S/rule-n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$S/rule-n"
    echo "$p $c sgr-$n $d" >> "$S/rules"; echo "sgr-$n" ;;
  *"ec2 revoke-security-group-ingress"*)
    id=$(printf '%s' "$*" | sed -n 's/.*--security-group-rule-ids \([^ ]*\).*/\1/p'); grep -v -E " $id( |$)" "$S/rules" > "$S/rules.t"; mv "$S/rules.t" "$S/rules" ;;
  *"ec2 describe-key-pairs"*) if [ -f "$S/key" ]; then if [ "$q" = 'KeyPairs[].KeyPairId' ]; then echo key-0a7; else get key; echo; fi; else echo; fi ;;
  *"ec2 import-key-pair"*) f=$(printf '%s' "$*" | sed -n 's/.*fileb:\/\/\([^ ]*\).*/\1/p'); [ -f "$f" ] || exit 255; put key "$(printf '%s' "$*" | sed -n 's/.*--key-name \([^ ]*\).*/\1/p')" > /dev/null ;;
  *"ec2 delete-key-pair"*) rm -f "$S/key" ;;
  *"ssm get-parameter"*) echo ami-0123 ;;
  *"ec2 describe-images"*) echo /dev/sda1 ;;
  *"ec2 describe-volumes --volume-ids"*|*"ec2 describe-snapshots"*)   # one resource by id: its state, or AWS's not-found error
    id=$(printf '%s' "$*" | sed -n 's/.*-ids \([^ ]*\).*/\1/p')
    if [ -f "$S/res-$id" ]; then cat "$S/res-$id"; else echo "An error occurred (InvalidResource.NotFound): $id does not exist" >&2; exit 254; fi ;;
  *"ec2 describe-volumes"*)
    if [ -f "$S/encrypted" ] && [ "${STUB_UNENCRYPTED:-0}" != 1 ]; then
      case "$q" in *VolumeId*) printf 'vol-0aa\t10\tTrue\tarn:aws:kms:eu-north-1:000000000000:key/aws-ebs\n' ;; *) printf 'True\tarn:aws:kms:eu-north-1:000000000000:key/aws-ebs\n' ;; esac
    else printf 'False\tNone\n'; fi ;;
  *"ec2 run-instances"*) case "$*" in *Encrypted=true*) touch "$S/encrypted" ;; *) rm -f "$S/encrypted" ;; esac; put inst i-0aa > /dev/null; put state running > /dev/null; put ip 198.51.100.10 > /dev/null; echo i-0aa ;;
  *"ec2 wait "*) : ;;
  *"ec2 describe-instances"*)
    st=$(get state)
    if has "--instance-ids"; then
      case "$q" in *State.Name) nl "$st" ;; *PublicIpAddress\'*|*PublicIpAddress) nl "$(get ip)" ;; *) printf '%s\t%s\tt3.micro\t%s\t2026-12-22\n' "$(get inst)" "$st" "$(get ip)" ;; esac
    else case "$st" in pending|running|stopping|stopped) get inst; echo ;; *) echo ;; esac; fi ;;
  *"ec2 start-instances"*) put state running > /dev/null; n=$(( $(cat "$S/ip-n" 2>/dev/null || echo 10) + 1 )); echo "$n" > "$S/ip-n"; put ip "198.51.100.$n" > /dev/null ;;
  *"ec2 stop-instances"*) put state stopped > /dev/null; rm -f "$S/ip" ;;
  *"ec2 terminate-instances"*) put state terminated > /dev/null; rm -f "$S/ip" ;;
  *"ec2 delete-route-table"*) rm -f "$S/rtb" "$S/route" ;;
  *"ec2 delete-subnet"*) rm -f "$S/subnet" ;;
  *"ec2 delete-security-group"*) [ "$(get state)" = terminated ] || [ ! -f "$S/inst" ] || { echo "DependencyViolation" >&2; exit 254; }; rm -f "$S/sg" "$S/rules" ;;
  *"ec2 delete-internet-gateway"*) [ ! -f "$S/igw-att" ] || { echo "DependencyViolation" >&2; exit 254; }; rm -f "$S/igw" ;;
  *"ec2 delete-vpc"*) [ ! -f "$S/subnet" ] && [ ! -f "$S/igw-att" ] || { echo "DependencyViolation" >&2; exit 254; }; rm -f "$S/vpc" ;;
  *"ec2 describe-tags"*)
    n=$(get nin); live=0; case "$*" in "--region $(get region) "*) ;; *) n="" ;; esac   # only in its own region
    [ -f "$S/vpc" ] || [ -f "$S/key" ] || { [ -f "$S/inst" ] && [ "$(get state)" != terminated ]; } && live=1
    if [ "$live" = 0 ] || [ -z "$n" ]; then echo
    elif [ "$q" = 'Tags[].Value' ]; then echo "$n"
    else [ -f "$S/tag-extra" ] && awk -v n="$n" '{print n "\t" $1 "\t" $2}' "$S/tag-extra"   # tags of resources the test adds
         for r in vpc subnet sg key; do [ -f "$S/$r" ] && printf '%s\t%s\t%s\n' "$n" "$r" "$(get "$r")"; done; [ -f "$S/inst" ] && [ "$(get state)" != terminated ] && printf '%s\tinstance\t%s\n' "$n" "$(get inst)"; true; fi ;;
  *) echo "aws-stub: unknown call: $*" >&2; exit 99 ;;
esac
