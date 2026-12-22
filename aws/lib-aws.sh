#!/usr/bin/env bash
# lib-aws.sh v1.0 - shared parts of the AWS server scripts (sourced, not run): the keys from aws.env, interactive input
# checked and asked again, and the VPN ports' rules reconciled to the listed addresses with the plain AWS CLI (D-35).
# No test of its own: covered by tools/test/test-aws-server.sh (stub aws, stub awsomnia).
# shellcheck disable=SC2034,SC2015  # variables are read by the sourcing scripts; in A && echo || B the echo never fails

# What AWS sees is neutral (the user, 2026-12-22): no project, server or purpose name in any tag, name, description
# or key comment; only the instance's number. The local names (D, server-d) stay in the instance folder.
AWS_NIN_KEY="nin"                         # every piece made carries nin=nin-<n>, the instance's number (list finds all)
AWS_RULE_PREFIX="nin:"                    # the description of every security-group rule these scripts make
AWS_VPN_PORTS="443 8443"                  # the Xray ports (server/setup-server.sh): Vision and XHTTP

# aws_env_load FILE: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY and an optional AWS_SESSION_TOKEN from FILE, written as
# for bash (KEY=VALUE or export KEY=VALUE, indented or not, the value bare, "double" or 'single' quoted, a trailing
# # comment, Windows line ends). Read, never sourced: nothing in it runs. Other keys and lines without = are refused.
aws_env_load() {
  local f="$1" line key val n=0
  [ -f "$f" ] || { echo "error: $f not found: copy aws.env.example to aws.env next to the scripts and fill in the keys" >&2; return 2; }
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1)); line="${line%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"                     # leading blanks
    case "$line" in ""|\#*) continue ;; esac
    case "$line" in export[[:space:]]*) line="${line#export}"; line="${line#"${line%%[![:space:]]*}"}" ;; esac
    case "$line" in *=*) ;; *) echo "error: $f: no = in line $n" >&2; return 2 ;; esac
    key="${line%%=*}"; key="${key%"${key##*[![:space:]]}"}"; val="${line#*=}"
    case "$val" in
      \"*) val="${val#\"}"; val="${val%%\"*}" ;;              # "double quoted": up to the closing quote
      \'*) val="${val#\'}"; val="${val%%\'*}" ;;              # 'single quoted'
      *) val="${val%%[[:space:]]#*}"; val="${val%"${val##*[![:space:]]}"}" ;;   # bare: a # comment and blanks dropped
    esac
    case "$key" in
      AWS_ACCESS_KEY_ID) AWS_ACCESS_KEY_ID="$val" ;;
      AWS_SECRET_ACCESS_KEY) AWS_SECRET_ACCESS_KEY="$val" ;;
      AWS_SESSION_TOKEN) AWS_SESSION_TOKEN="$val" ;;
      *) echo "error: $f: unknown key '$key' in line $n (accepted: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN)" >&2; return 2 ;;
    esac
  done < "$f"
  [ -n "${AWS_ACCESS_KEY_ID:-}" ] && [ -n "${AWS_SECRET_ACCESS_KEY:-}" ] || { echo "error: $f: AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY are required" >&2; return 2; }
  export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
  if [ -n "${AWS_SESSION_TOKEN:-}" ]; then export AWS_SESSION_TOKEN; else unset AWS_SESSION_TOKEN; fi
}

# awsc ARGS...: the AWS CLI with only the loaded keys and the region (no profile, no stray AWS_* settings).
awsc() { env -u AWS_PROFILE -u AWS_DEFAULT_PROFILE AWS_PAGER="" aws --region "$AWS_REGION" "$@"; }

aws_check_cidr() {   # CIDR -> 0 when it is an IPv4 address with /0-/32
  [[ "$1" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})/([0-9]{1,2})$ ]] || return 1
  local i; for i in 1 2 3 4; do [ "${BASH_REMATCH[$i]}" -le 255 ] || return 1; done
  [ "${BASH_REMATCH[5]}" -le 32 ]
}

# aws_ports_reconcile SG "PORTS" "CIDRS" APPLY: on each port, exactly CIDRS are admitted among this tool's own rules
# (description starting with AWS_RULE_PREFIX); missing ones are added, own ones not listed are removed, rules made by
# anyone else are left alone. Prints one line per change; APPLY=0 only says what it would do.
aws_ports_reconcile() {
  local sg="$1" ports="$2" cidrs="$3" apply="$4" p c have
  for p in $ports; do
    have=$(awsc ec2 describe-security-group-rules --filters "Name=group-id,Values=$sg" \
      --query "SecurityGroupRules[?IsEgress==\`false\` && FromPort==\`$p\` && ToPort==\`$p\` && starts_with(Description || '', '$AWS_RULE_PREFIX')].[CidrIpv4,SecurityGroupRuleId]" \
      --output text 2>/dev/null) || { echo "  FAILED to read the rules of $sg"; return 1; }
    for c in $cidrs; do
      if printf '%s\n' "$have" | awk '{print $1}' | grep -q -x -F -- "$c"; then echo "  port $p from $c: exists"
      elif [ "$apply" = 1 ]; then
        awsc ec2 authorize-security-group-ingress --group-id "$sg" \
          --ip-permissions "IpProtocol=tcp,FromPort=$p,ToPort=$p,IpRanges=[{CidrIp=$c,Description=${AWS_RULE_PREFIX}in}]" > /dev/null \
          && echo "  port $p from $c: added" || { echo "  port $p from $c: FAILED"; return 1; }
      else echo "  port $p from $c: would add"; fi
    done
    while read -r c id; do
      [ -n "${c:-}" ] || continue
      case " $cidrs " in *" $c "*) continue ;; esac
      if [ "$apply" = 1 ]; then
        awsc ec2 revoke-security-group-ingress --group-id "$sg" --security-group-rule-ids "$id" > /dev/null \
          && echo "  port $p from $c: removed (not listed)" || { echo "  port $p from $c: remove FAILED"; return 1; }
      else echo "  port $p from $c: would remove (not listed)"; fi
    done <<< "$have"
  done
}

# ---- Interactive input: a wrong answer is explained and asked again; never a halt at the terminal ----
# Answers are read from file descriptor 3, opened once on $AWS_TTY_IN (default /dev/tty) by aws_input_open, so every
# question, also inside $( ), reads the next line. AWS_TTY_IN and AWS_FORCE_TTY=1 exist for the tests (a file of answers).
aws_input_open() { exec 3< "${AWS_TTY_IN:-/dev/tty}"; }
aws_ask() {   # QUESTION -> the answer on stdout (the question on stderr); 1 at the end of the input
  local r; printf '%s' "$1" >&2; IFS= read -r r <&3 || { echo >&2; return 1; }; printf '%s' "$r"
}
v_cidr() { aws_check_cidr "$1" || { echo "  not valid: '$1' (wanted one address as a.b.c.d/32, or a range a.b.c.d/nn)" >&2; return 1; }; }
v_cidrs() { local c; for c in $1; do v_cidr "$c" || return 1; done; }
v_cidrs_req() { [ -n "${1// /}" ] || { echo "  not valid: at least one address is needed" >&2; return 1; }; v_cidrs "$1"; }
v_pubkey() {
  [ -f "$1" ] && [ -r "$1" ] || { echo "  not valid: no readable file '$1'" >&2; return 1; }
  case "$(head -n 1 "$1")" in ssh-ed25519\ *|ssh-rsa\ *|ecdsa-sha2-*) return 0 ;; esac
  echo "  not valid: $1 is not an SSH public key (.pub); a private key is never passed" >&2; return 1
}
v_name() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,20}$ ]] || { echo "  not valid: '$1' (letters, digits, - and _, up to 21)" >&2; return 1; }; }
# aws_fix VAR VALIDATOR QUESTION: until VALIDATOR accepts the value: at a terminal ask again, else exit 2
aws_fix() {
  local v
  while ! "$2" "${!1}"; do
    [ "${tty:-0}" = 1 ] || exit 2
    v=$(aws_ask "$3") || { echo "error: no more input" >&2; exit 2; }
    printf -v "$1" '%s' "$v"
  done
}
