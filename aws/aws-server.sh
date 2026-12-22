#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2012,SC2018,SC2019  # parameters are set by p_def/p_complete (lib/params.sh); ls only lists
# the tool's own folder names; instance names are ASCII (name check)
# aws-server.sh v1.4 - VPN server instances on AWS EC2 with the plain AWS CLI (server D, D-35): create, start, stop,
# status, the firewall's address lists, delete one, or erase everything this tool ever made, in one command.
#
# Without --action it asks: a menu of the instances it knows and what to do. Each instance has its own folder,
# aws/instances/server-<name>/ (git-ignored): ssh_config at the top; keys/ (the SSH key, its passphrase, known_hosts);
# state/ (state.env: region, type, address lists, number; events.log; addresses.log: every public address it had);
# logs/ (one evidence log per action, also the mac/ scripts' logs when given --log-dir .../logs). A folder from before
# this layout is moved into it by the next action (v1.1; the Keychain entry follows the key's new path).
# Firewall rules: the tool only adds (create and allow): an address on a port is added when nothing admits it yet,
# and nothing already there is ever changed or removed, whoever made it (v1.2, the user; L93). The ids of the rules it
# made are recorded in state.env RULES=. To take an address away, use the AWS console (or delete the instance). The keys come from aws/aws.env next to this script
# (KEY=VALUE, never sourced; template aws/aws.env.example; git-ignored).
#
# create    from a specification in aws/specs/<spec>.json (region, zone, instance type, Ubuntu release and arch, disk,
#           network ranges, SSH and VPN ports; checked by aws/spec.py: an unknown key or a wrong type stops it): the
#           specs are listed and you choose one (--spec in scripts), then confirm. It makes its own network (VPC,
#           gateway, public subnet, default route), a security group with SSH from one address and the VPN ports only
#           from listed addresses (D-35), the SSH public key and an on-demand instance; prints the public address. Run
#           again: makes only what is missing. Then docs/NEW-SERVER.md from step 3; setup-server.sh with --camouflage
#           (no neighbour scan on AWS).
# stop      stops the instance (the disk and its setup stay; only the disk is billed, plus nothing for the address).
# start     starts it again; AWS gives a NEW public address on every start (general knowledge, confirmed by the log on
#           first use): it is printed and logged, with the router command for it (router/podkop-host.sh --replace).
#           This is how a blocked address is replaced (D-34): stop, start.
# allow     adds addresses: SSH from (--ssh-from) and the VPN ports (--allow); removes nothing.
# ports     one address (--ip) gets exactly the listed TCP ports (--ports): missing ones added, every other rule for
#           that same address removed (also hand-made ones); other addresses untouched; shows the plan, asks (--yes).
# status    state, address, the rules; changes nothing.
# list      every resource this tool made (tag key nin), all instances and regions: number, type, id and its real state
#           in AWS (instances, volumes, snapshots; "not found (tag only)" when AWS keeps a tag of a gone resource, v1.4).
# delete    the instance and everything made for it (asks; --yes in scripts).
# erase-all every resource carrying a nin tag in every region the folders and the specs name (asks you to
#           type ERASE; --confirm ERASE in scripts). The folders stay, as the record.
# Every piece carries the tag nin=nin-<number>; resources are found by that tag, never by a stored id alone.
#
# Behaviour: at a terminal a wrong answer or value is explained and asked again (in scripts, without a terminal, it
# ends with exit 2). Each instance has its own SSH key (ed25519) in its folder, encrypted with a random passphrase
# kept in the macOS Keychain and, for recovery, in the folder (passphrase, mode 600); root logs in with it; an
# ssh_config follows its address (ssh -F aws/instances/server-<name>/ssh_config server-<name>); events.log and
# STATUS= in state.env mark its life. AWS sees only neutral names: each instance a number nin-<n> (never reused),
# every resource tagged nin=nin-<n> and named nin-<n>-<role>; the local name maps to it in state.env (NIN=).
#
# Usage:  bash aws/aws-server.sh                          (the menu)
#         bash aws/aws-server.sh --action create --name D --ssh-from "203.0.113.7/32 198.51.100.9/32" \
#              [--allow "203.0.113.7/32 198.51.100.0/24"] [--spec stockholm-t3micro] [--yes]
#         bash aws/aws-server.sh --action start|stop|status|delete|allow --name D
#         bash aws/aws-server.sh --action erase-all [--confirm ERASE]
# Exit: 0 done, 1 an AWS call failed or not confirmed, 2 wrong usage (also a missing or bad aws.env).
# Tested by tools/test/test-aws-server.sh (stub aws).
set -u
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/.." && pwd)
# shellcheck source=lib/params.sh
. "$root/lib/params.sh"
# shellcheck source=aws/lib-aws.sh
. "$here/lib-aws.sh"
p_def action   --action        opt "enum:create|start|stop|status|allow|ports|delete|erase-all|list" - "what to do (none: the menu)"
p_def name     --name          opt name   -          "the instance's name, e.g. D (tag value server-<name>)"
p_def spec     --spec          opt name   -          "the specification aws/specs/<spec>.json (create; none: choose from the list)"
p_def sdir     --specs-dir     opt text   "$here/specs" "the folder of the specifications"
p_def ssh_from --ssh-from      opt text   -          "addresses SSH is allowed from, space-separated a.b.c.d/nn (create, allow)"
p_def allow    --allow         opt text   -          "addresses the VPN ports admit, space-separated CIDRs (create, allow)"
p_def ip       --ip            opt text   -          "one address a.b.c.d/nn (ports)"
p_def portsl   --ports         opt text   -          "the exact TCP ports for --ip, space-separated (ports)"
p_def yes      --yes           bool -     -          "do not ask before create or delete"
p_def confirm  --confirm       opt text   -          "erase-all without asking: the word ERASE"
p_def envf     --env           opt text   "$here/aws.env" "the keys file"
p_def idir     --instances-dir opt text   "$here/instances" "the folder of the per-instance folders"
p_parse "$@"
tty=0; [ -t 0 ] && [ "${P_NONINTERACTIVE:-0}" != 1 ] && tty=1
[ "${AWS_FORCE_TTY:-0}" = 1 ] && tty=1   # the tests: answers from the file AWS_TTY_IN
[ "$tty" = 0 ] || aws_input_open || { echo "error: cannot read answers from ${AWS_TTY_IN:-/dev/tty}" >&2; exit 2; }
v_action() { case "$1" in create|start|stop|status|allow|ports|delete|erase-all|list) return 0 ;; esac
  echo "  not valid: '$1' (one of: create start stop status allow ports delete erase-all list)" >&2; return 1; }
menu() {   # no --action: list the instances, ask the action and the name until each is valid (VPN_ACTION / VPN_NAME)
  local n="" a=""
  echo "Instances in $(p_value --instances-dir):" >&2
  for d in "$(p_value --instances-dir)"/*/; do [ -f "$d/state/state.env" ] || [ -f "$d/state.env" ] && echo "  $(basename "$d")" >&2; done
  local qa="Action (create, start, stop, status, allow, ports, delete, erase-all, list): " qn="Instance name (e.g. D): "
  a=$(aws_ask "$qa") || exit 2; aws_fix a v_action "$qa"; export VPN_ACTION="$a"
  case "$a" in erase-all|list) return 0 ;; esac
  n=$(aws_ask "$qn") || exit 2; aws_fix n v_name "$qn"; export VPN_NAME="$n"
}
if [ -z "$(p_value --action)" ]; then [ "$tty" = 1 ] || { echo "error: give --action (no terminal for the menu)" >&2; exit 2; }; menu; fi
case "$(p_value --action)" in
  create) for f in --name --ssh-from; do p_kind "$f" req; done ;;
  start|stop|status|allow|delete) p_kind --name req ;;
  ports) for f in --name --ip --ports; do p_kind "$f" req; done ;;
esac
p_complete
if [ "$action" = create ]; then
  aws_fix ssh_from v_cidrs_req "SSH from (one or more addresses a.b.c.d/32, space-separated): "
  command -v ssh-keygen > /dev/null || { echo "error: ssh-keygen is needed to make the instance's key" >&2; exit 2; }
else aws_fix ssh_from v_cidrs "SSH from, addresses to add (a.b.c.d/nn, space-separated; Enter: none): "; fi
[ "$action" != ports ] || { aws_fix ip v_cidr "Address (one, a.b.c.d/nn): "; aws_fix portsl v_ports "Its exact TCP ports (space-separated): "; }
aws_fix allow v_cidrs "VPN ports from (addresses a.b.c.d/nn, space-separated; Enter for none): "
aws_env_load "$envf" || exit 2
command -v aws > /dev/null || { echo "error: the AWS CLI (aws) is not installed" >&2; exit 2; }
# shellcheck source=aws/aws-server-steps.sh
. "$here/aws-server-steps.sh"
migrate_all() { local d f; for d in "$idir"/*/; do dir="${d%/}"; layout_migrate; done
  for f in "$idir"/EVIDENCE-*; do [ -f "$f" ] && { mkdir -p "$idir/logs"; mv -f -- "$f" "$idir/logs/"; }; done; }
case "$action" in
  erase-all) migrate_all; do_erase_all ;;
  list) migrate_all; do_list ;;
  create) tag="server-$(printf '%s' "$name" | tr 'A-Z' 'a-z')"; dir="$idir/$tag"; layout_migrate; choose_spec; do_create ;;
  *) tag="server-$(printf '%s' "$name" | tr 'A-Z' 'a-z')"; dir="$idir/$tag"; layout_migrate; "do_${action//-/_}" ;;
esac
