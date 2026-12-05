# zh-description: Bitwarden/Vaultwarden CLI: find items, copy passwords, notes, TOTP; generate passwords
#
# Needs: bw (brew install bitwarden-cli), jq. Docs: helpers/bitwarden/README.md
# Nothing here prints a secret: values go to the clipboard (auto-cleared)
# or down a pipe.

_zh_help_bitwarden() {
  cat <<'EOF'
Bitwarden helpers (docs: helpers/bitwarden/README.md)

  bwu                   Unlock this terminal (asks for master password), then sync
  bwl                   Lock again
  bws <text>            Find items (case-insensitive): name, username, ID. No secrets
  bwp <name|ID>         Copy password to clipboard        (clears after 30 s)
  bwn <name|ID>         Copy notes to clipboard           (clears after 30 s)
  bwt <name|ID>         Copy current TOTP code            (clears after 30 s)
  bwgen [length]        New random password, default 24   (clears after 60 s)
  bwphrase [words]      New passphrase, default 4 words   (clears after 60 s)

<name> must match an item's name exactly (any case); otherwise use the ID
that bws shows. Typical use:  bwu  ->  bws github  ->  bwp "GitHub"  ->  bwl
EOF
}

# Unlock / lock. The session key lives only in this terminal's environment.
bwu() {
  zh_require bw jq || return 1
  export BW_SESSION="$(bw unlock --raw)"
  if [[ -z $BW_SESSION ]]; then
    unset BW_SESSION
    zh_err "Unlock failed"
    return 1
  fi
  bw sync >/dev/null && zh_info "Vault unlocked"
}

bwl() {
  bw lock >/dev/null 2>&1
  unset BW_SESSION
  zh_info "Vault locked"
}

_bw_unlocked() {
  [[ -n $BW_SESSION ]] && return 0
  zh_err "Vault locked - run bwu first"
  return 1
}

# bws <text>: list matching items. Reads the item list (which contains
# secrets) but only jq sees it; only name, username and ID are printed.
bws() {
  _bw_unlocked || return 1
  bw list items |
    jq -r --arg q "$*" '.[]
      | select(.name | ascii_downcase | contains($q | ascii_downcase))
      | [.name, (.login.username // "-"), .id] | @tsv' |
    sort | column -t -s $'\t'
}

# _bw_id <exact name or ID>: prints one item's ID. Plain `bw get` matches
# parts of names and URLs, so "ui.com" can find several items; this insists
# on an exact name (any case) or an ID.
_bw_id() {
  _bw_unlocked || return 1
  local q=$1 ids
  local -a list
  if [[ $q =~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' ]]; then
    print -r -- "$q"; return 0
  fi
  ids="$(bw list items | jq -r --arg q "$q" \
    '.[] | select((.name | ascii_downcase) == ($q | ascii_downcase)) | .id')"
  list=(${(f)ids})
  if (( ${#list} == 1 )); then print -r -- "$list[1]"; return 0; fi
  if (( ${#list} == 0 )); then
    zh_err "No item named exactly \"$q\" - try: bws $q"
  else
    zh_err "${#list} items named \"$q\" - use the ID from: bws $q"
  fi
  return 1
}

bwp() { local id; id="$(_bw_id "$*")" || return 1; bw get password "$id" | zh_copy_secret 30 "Password"; }
bwn() { local id; id="$(_bw_id "$*")" || return 1; bw get notes "$id"    | zh_copy_secret 30 "Notes"; }
bwt() { local id; id="$(_bw_id "$*")" || return 1; bw get totp "$id"     | zh_copy_secret 30 "TOTP code"; }

bwgen() {
  zh_require bw || return 1
  bw generate -ulns --length "${1:-24}" | zh_copy_secret 60 "Password (${1:-24} chars)"
}

bwphrase() {
  zh_require bw || return 1
  bw generate --passphrase --words "${1:-4}" --separator - --capitalize --includeNumber |
    zh_copy_secret 60 "Passphrase (${1:-4} words)"
}
