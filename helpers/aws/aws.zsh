# zh-description: AWS CLI: switch profiles (fuzzy picker), MFA sessions, assume roles, prompt segment
#
# Needs: aws (AWS CLI v2). Optional: fzf (profile picker). Docs: helpers/aws/README.md
#
# How it works: `awsp` sets AWS_PROFILE. `awsmfa` and `awsrole` get temporary
# keys from AWS STS and put them in AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY /
# AWS_SESSION_TOKEN for this terminal only (the AWS CLI and SDKs use those
# first). `awsoff` clears them all. Nothing is written to ~/.aws.
#
# The original command names (aws_set_creds, aws_auth_mfa, ...) still work.

zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS 2>/dev/null

_zh_help_aws() {
  cat <<'EOF'
AWS helpers (docs: helpers/aws/README.md)

  awsl                      List profiles (* = current, sso = SSO profile)
  awsp [profile]            Switch profile (clears old keys), then show who you are.
                            No profile: pick one from a searchable list (needs fzf)
  awswho                    Who am I: profile, account, ARN, region, time left
  awsmfa [--hours N] [code] MFA session for this profile (asks for the code if not given)
  awsrole <role> [account]  Assume a role in this or another account
  awsrole -arn <role-arn>   ...or by full role ARN
  awsback                   Drop the last role, back to the MFA/profile you had
  awsoff                    Clear all AWS keys and the profile from this terminal
  awsr [region|-]           Show / set / clear (-) the region for this terminal

Prompt: aws_prompt_info (any prompt), or Powerlevel10k element aws_prompt_info.
Old names still work: aws_profiles aws_set_creds aws_check_creds aws_auth_mfa
aws_assume_role aws_unset_creds.   Typical:  awsp work-dev -> awsmfa -> ... -> awsoff
EOF
}

# --- Small internals ----------------------------------------------------------

_aws_config_file() { print -r -- "${AWS_CONFIG_FILE:-$HOME/.aws/config}"; }
_aws_creds_file()  { print -r -- "${AWS_SHARED_CREDENTIALS_FILE:-$HOME/.aws/credentials}"; }

# Profiles as "name<TAB>sso|-", from ~/.aws/config ([default], [profile x])
# and ~/.aws/credentials ([x]), merged and sorted.
_aws_profile_table() {
  local cfg creds
  cfg=$(_aws_config_file); creds=$(_aws_creds_file)
  {
    [[ -r $cfg ]] && awk '
      function out() { if (name != "") print name "\t" (sso ? "sso" : "-") }
      /^[ \t]*\[/ {
        out(); name = ""; sso = 0
        line = $0; gsub(/^[ \t]*\[[ \t]*|[ \t]*\][ \t]*$/, "", line)
        if (line == "default") name = "default"
        else if (line ~ /^profile[ \t]+/) { sub(/^profile[ \t]+/, "", line); name = line }
        next
      }
      name != "" && /^[ \t]*(sso_session|sso_start_url)[ \t]*=/ { sso = 1 }
      END { out() }' "$cfg"
    [[ -r $creds ]] && awk '/^[ \t]*\[/ { l = $0; gsub(/^[ \t]*\[[ \t]*|[ \t]*\][ \t]*$/, "", l); print l "\t-" }' "$creds"
  } | sort -t $'\t' -k1,1 -k2,2r | awk -F '\t' '!seen[$1]++'
}

_aws_is_sso() { _aws_profile_table | awk -F '\t' -v p="$1" '$1 == p && $2 == "sso" { f = 1 } END { exit !f }'; }

# ISO-8601 time from AWS (e.g. 2026-12-05T20:10:33Z or ...+00:00) -> epoch seconds.
_aws_epoch() {
  local s=$1 base rest off=0 t
  base=${s[1,19]}; rest=${s[20,-1]}
  rest=${rest#.[0-9]*}; rest=${rest##[0-9]#}
  if [[ $rest =~ '^([+-])([0-9][0-9]):?([0-9][0-9])$' ]]; then
    off=$(( (match[2] * 3600 + match[3] * 60) * (${match[1]}1) ))
  fi
  t=$(export TZ=UTC; strftime -r '%Y-%m-%dT%H:%M:%S' "$base" 2>/dev/null) || return 1
  print -r -- $(( t - off ))
}

# Seconds -> "3h12m" / "41m" / "<1m"
_aws_left() {
  local s=$1
  (( s < 60 )) && { print -r -- "<1m"; return; }
  (( s >= 3600 )) && { printf '%dh%02dm\n' $(( s / 3600 )) $(( s % 3600 / 60 )); return; }
  printf '%dm\n' $(( s / 60 ))
}

# Sets REPLY to seconds left for an expiry string (negative = expired); caches.
typeset -gA _ZH_AWS_EPOCH_CACHE
_aws_secs_left() {
  local exp=$1 e
  [[ -z $exp ]] && return 1
  e=${_ZH_AWS_EPOCH_CACHE[$exp]}
  if [[ -z $e ]]; then
    e=$(_aws_epoch "$exp") || return 1
    _ZH_AWS_EPOCH_CACHE[$exp]=$e
  fi
  REPLY=$(( e - EPOCHSECONDS ))
}

# Identity as "account<TAB>arn<TAB>userid" (fails if credentials don't work).
_aws_identity() {
  aws sts get-caller-identity --query '[Account,Arn,UserId]' --output text 2>/dev/null
}

# --- Commands -----------------------------------------------------------------

awsl() {
  local name kind cur=${AWS_PROFILE:-$AWS_DEFAULT_PROFILE} mark rows
  rows=$(_aws_profile_table)
  if [[ -z $rows ]]; then
    zh_err "No profiles found in $(_aws_config_file) or $(_aws_creds_file)"
    return 1
  fi
  print -r -- "$rows" | while IFS=$'\t' read -r name kind; do
    mark=" "; [[ $name == "$cur" ]] && mark="*"
    [[ $kind == "-" ]] && kind=""
    printf '%s %-30s %s\n' "$mark" "$name" "$kind"
  done
}

awsp() {
  zh_require aws || return 1
  local p=$1 id
  if [[ -z $p ]]; then
    if (( $+commands[fzf] )); then
      p=$(_aws_profile_table | cut -f1 | fzf --prompt='AWS profile> ' --height=40% --reverse) || return 1
    else
      awsl
      zh_err "Usage: awsp <profile>   (install fzf to pick from a list: brew install fzf)"
      return 1
    fi
  fi
  if ! _aws_profile_table | cut -f1 | grep -qxF -- "$p"; then
    zh_err "Profile '$p' not found. Profiles:"
    awsl >&2
    return 1
  fi
  awsoff -q
  export AWS_PROFILE=$p
  if ! id=$(_aws_identity); then
    if _aws_is_sso "$p"; then
      zh_info "SSO profile '$p' needs a sign-in - opening your browser..."
      aws sso login --profile "$p" || return 1
    fi
  fi
  awswho
}

awswho() {
  zh_require aws || return 1
  local id account arn userid region
  if ! id=$(_aws_identity); then
    zh_err "Credentials not working for profile '${AWS_PROFILE:-default}'."
    zh_err "  Try: awsp <profile>, then awsmfa if it needs MFA"
    return 1
  fi
  IFS=$'\t' read -r account arn userid <<< "$id"
  region=${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null)}}
  print -r -- "Profile:  ${AWS_PROFILE:-default}"
  print -r -- "Account:  $account"
  print -r -- "ARN:      $arn"
  print -r -- "User ID:  $userid"
  print -r -- "Region:   ${region:--}"
  if [[ -n $AWS_ROLE ]] && _aws_secs_left "$AWS_SESSION_EXPIRY"; then
    print -r -- "Role:     $AWS_ROLE ($( (( REPLY > 0 )) && _aws_left $REPLY || print expired) left)"
  fi
  if [[ -n $AWS_MFA_EXPIRY ]] && _aws_secs_left "$AWS_MFA_EXPIRY"; then
    print -r -- "MFA:      $( (( REPLY > 0 )) && print "$(_aws_left $REPLY) left" || print expired)"
  fi
}

awsmfa() {
  zh_require aws || return 1
  local hours="" code="" p serial out key secret token exp
  while (( $# )); do
    case $1 in
      --hours) hours=$2; shift 2 ;;
      -h|--help) zh_info "Usage: awsmfa [--hours N] [code]"; return 0 ;;
      *) code=$1; shift ;;
    esac
  done
  p=${AWS_PROFILE:-default}
  if [[ -n $AWS_SESSION_TOKEN ]]; then
    zh_err "Already using temporary keys (MFA or role). Start again with: awsp $p"
    return 1
  fi
  if ! _aws_identity >/dev/null; then
    zh_err "Profile '$p' credentials don't work - check with: awswho"
    return 1
  fi
  serial=$(aws configure get mfa_serial --profile "$p" 2>/dev/null)
  if [[ -z $serial ]]; then
    zh_err "No mfa_serial set for profile '$p'. Add a line under [profile $p] in $(_aws_config_file):"
    zh_err "  mfa_serial = arn:aws:iam::<account-id>:mfa/<device-name>"
    zh_err "(IAM console -> Security credentials -> your MFA device shows the ARN)"
    return 1
  fi
  if [[ -z $code ]]; then
    read -rs "code?MFA code for [$p]: " || return 1
    print
  fi
  if [[ ! $code =~ '^[0-9]{6}$' ]]; then
    zh_err "The MFA code should be 6 digits"
    return 1
  fi
  if [[ -n $hours && ! $hours =~ '^[0-9]+$' ]]; then
    zh_err "--hours needs a whole number (AWS allows 1-36; default 12)"
    return 1
  fi
  out=$(aws sts get-session-token --serial-number "$serial" --token-code "$code" \
        ${hours:+--duration-seconds $(( hours * 3600 ))} \
        --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken,Expiration]' \
        --output text) || { zh_err "MFA request failed (wrong or reused code?)"; return 1; }
  IFS=$'\t' read -r key secret token exp <<< "$out"
  if [[ -z $key || -z $secret || -z $token ]]; then
    zh_err "MFA failed: AWS returned no keys"
    return 1
  fi
  export AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=$secret AWS_SESSION_TOKEN=$token
  export AWS_MFA_EXPIRY=$exp
  code=""; key=""; secret=""; token=""; out=""
  if _aws_secs_left "$AWS_MFA_EXPIRY"; then
    zh_info "MFA OK for '$p' - valid for $(_aws_left $REPLY)"
  else
    zh_info "MFA OK for '$p'"
  fi
}

awsrole() {
  zh_require aws || return 1
  if (( $# < 1 )) || [[ $1 == -arn && -z $2 ]]; then
    zh_err "Usage: awsrole <role-name> [<account-id>]   or   awsrole -arn <role-arn>"
    return 1
  fi
  local id account arn userid role_arn target user session out key secret token exp
  if ! id=$(_aws_identity); then
    zh_err "Credentials not working - run awsp <profile> (and awsmfa if needed) first"
    return 1
  fi
  IFS=$'\t' read -r account arn userid <<< "$id"
  if [[ $1 == -arn ]]; then
    role_arn=$2; target=${${role_arn#arn:aws*:iam::}%%:*}
  else
    target=${2:-$account}; role_arn="arn:aws:iam::${target}:role/$1"
  fi
  # Session name shows who assumed the role in CloudTrail: user (+ current role),
  # prefixed with the source account when crossing accounts.
  user=${arn##*/}
  [[ $userid == AROA* ]] && user="${${arn#*:assumed-role/}%%/*}-${userid#*:}"
  session=$user; [[ $target != "$account" ]] && session="${account}-${user}"
  session=${${session//[^A-Za-z0-9+=,.@-]/-}[1,64]}

  out=$(aws sts assume-role --role-arn "$role_arn" --role-session-name "$session" \
        --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken,Expiration]' \
        --output text) || { zh_err "Assume role failed for $role_arn"; return 1; }
  IFS=$'\t' read -r key secret token exp <<< "$out"
  if [[ -z $key || -z $secret || -z $token ]]; then
    zh_err "Assume role failed: AWS returned no keys"
    return 1
  fi
  # Remember what we had (not exported, so other programs never see it).
  typeset -g _ZH_AWS_PREV_SET=1
  typeset -g _ZH_AWS_PREV_KEY=$AWS_ACCESS_KEY_ID _ZH_AWS_PREV_SECRET=$AWS_SECRET_ACCESS_KEY
  typeset -g _ZH_AWS_PREV_TOKEN=$AWS_SESSION_TOKEN _ZH_AWS_PREV_ROLE=$AWS_ROLE
  typeset -g _ZH_AWS_PREV_ROLE_ARN=$AWS_ROLE_ARN _ZH_AWS_PREV_EXPIRY=$AWS_SESSION_EXPIRY

  export AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=$secret AWS_SESSION_TOKEN=$token
  export AWS_SESSION_EXPIRY=$exp AWS_ROLE=${role_arn##*/} AWS_ROLE_ARN=$role_arn
  key=""; secret=""; token=""; out=""
  if _aws_secs_left "$AWS_SESSION_EXPIRY"; then
    zh_info "Assumed role $role_arn - valid for $(_aws_left $REPLY). awsback to drop it."
  else
    zh_info "Assumed role $role_arn. awsback to drop it."
  fi
}

awsback() {
  if [[ -z $_ZH_AWS_PREV_SET ]]; then
    zh_err "No role to go back from (awsback undoes the last awsrole)"
    return 1
  fi
  local v
  for v in AWS_ACCESS_KEY_ID:_ZH_AWS_PREV_KEY AWS_SECRET_ACCESS_KEY:_ZH_AWS_PREV_SECRET \
           AWS_SESSION_TOKEN:_ZH_AWS_PREV_TOKEN AWS_ROLE:_ZH_AWS_PREV_ROLE \
           AWS_ROLE_ARN:_ZH_AWS_PREV_ROLE_ARN AWS_SESSION_EXPIRY:_ZH_AWS_PREV_EXPIRY; do
    if [[ -n ${(P)${v#*:}} ]]; then export "${v%%:*}=${(P)${v#*:}}"; else unset "${v%%:*}"; fi
  done
  _aws_forget_prev
  zh_info "Dropped the role${AWS_ROLE:+ (back to role $AWS_ROLE)}."
}

_aws_forget_prev() {
  unset _ZH_AWS_PREV_SET _ZH_AWS_PREV_KEY _ZH_AWS_PREV_SECRET _ZH_AWS_PREV_TOKEN \
        _ZH_AWS_PREV_ROLE _ZH_AWS_PREV_ROLE_ARN _ZH_AWS_PREV_EXPIRY
}

# awsoff [-q]: clear every AWS credential variable (incl. ones older versions
# of this plugin left behind) and the profile. The region is kept (awsr - clears it).
awsoff() {
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_SECURITY_TOKEN \
        AWS_MFA_EXPIRY AWS_SESSION_EXPIRY AWS_ROLE AWS_ROLE_ARN AWS_PROFILE \
        AWS_MFA_ACCESS_KEY_ID AWS_MFA_SECRET_ACCESS_KEY AWS_MFA_SESSION_TOKEN \
        AWS_PREMFA_ACCESS_KEY_ID AWS_PREMFA_SECRET_ACCESS_KEY AWS_PREMFA_SESSION_TOKEN \
        AWS_PREASSUME_ACCESS_KEY_ID AWS_PREASSUME_SECRET_ACCESS_KEY AWS_PREASSUME_SESSION_TOKEN \
        AWS_ASSUMED_ACCESS_KEY_ID AWS_ASSUMED_SECRET_ACCESS_KEY AWS_ASSUMED_SESSION_TOKEN
  _aws_forget_prev
  [[ $1 == -q ]] || zh_info "AWS keys and profile cleared from this terminal"
}

awsr() {
  local r=$1
  if [[ -z $r ]]; then
    r=${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2>/dev/null)}}
    print -r -- "${r:-no region set}"
  elif [[ $r == - ]]; then
    unset AWS_REGION AWS_DEFAULT_REGION
    zh_info "Region cleared (the profile's region applies, if it has one)"
  elif [[ $r =~ '^[a-z]{2}(-[a-z]+)+-[0-9]+$' ]]; then
    export AWS_REGION=$r AWS_DEFAULT_REGION=$r
    zh_info "Region: $r (this terminal)"
  else
    zh_err "'$r' doesn't look like a region (e.g. eu-west-2)"
    return 1
  fi
}

# --- Prompt -------------------------------------------------------------------

# Sets REPLY to the prompt text, and _ZH_AWS_PROMPT_EXPIRED=1 if expired.
_aws_prompt_text() {
  REPLY=""; typeset -g _ZH_AWS_PROMPT_EXPIRED=""
  local p=${AWS_PROFILE:-$AWS_DEFAULT_PROFILE}
  [[ -z $p ]] && return 1
  local text=$p
  if [[ -n $AWS_ROLE ]]; then
    text="$p › $AWS_ROLE"
    if _aws_secs_left "$AWS_SESSION_EXPIRY"; then
      if (( REPLY > 0 )); then text+=" ($(_aws_left $REPLY))"; else text+=" (expired)"; _ZH_AWS_PROMPT_EXPIRED=1; fi
    fi
  elif [[ -n $AWS_MFA_EXPIRY ]] && _aws_secs_left "$AWS_MFA_EXPIRY"; then
    if (( REPLY > 0 )); then text+=" (MFA $(_aws_left $REPLY))"; else text+=" (MFA expired)"; _ZH_AWS_PROMPT_EXPIRED=1; fi
  fi
  REPLY=$text
}

# For any prompt, e.g. in ~/.zshrc:  setopt PROMPT_SUBST; RPROMPT='$(aws_prompt_info)'
aws_prompt_info() { _aws_prompt_text && print -rn -- "$REPLY"; }

# Powerlevel10k: add `aws_prompt_info` to POWERLEVEL9K_LEFT/RIGHT_PROMPT_ELEMENTS.
prompt_aws_prompt_info() {
  _aws_prompt_text || return
  local colour=3
  [[ -n $_ZH_AWS_PROMPT_EXPIRED ]] && colour=204
  p10k segment -f $colour -t "$REPLY" -i AWS_ICON -r
}

# --- Original names (compatibility) -------------------------------------------
aws_profiles()    { _aws_profile_table | cut -f1; }
aws_set_creds()   { awsp "$@"; }
aws_check_creds() { awswho "$@"; }
aws_auth_mfa()    { awsmfa "$@"; }
aws_assume_role() { awsrole "$@"; }
aws_unset_creds() { awsoff "$@"; }
