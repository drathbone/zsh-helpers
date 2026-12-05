# zsh-helpers: shared functions used by every helper.
# Loaded by load.zsh. Functions here start with `zh_` so they never clash
# with your own.

# --- Messages ---------------------------------------------------------------
zh_info() { print -r -- "$*"; }
zh_err()  { print -ru2 -- "$*"; }

# zh_require <command>... : true if every command is installed, else says
# which are missing (and how to get them, where known) and returns 1.
zh_require() {
  local cmd missing=()
  for cmd in "$@"; do
    (( $+commands[$cmd] )) || missing+=("$cmd")
  done
  (( ${#missing} == 0 )) && return 0
  zh_err "Missing: ${missing[*]}"
  for cmd in "${missing[@]}"; do
    case $cmd in
      bw)     zh_err "  install: brew install bitwarden-cli" ;;
      jq)     zh_err "  install: brew install jq" ;;
      aws)    zh_err "  install: brew install awscli" ;;
      docker) zh_err "  install: Docker Desktop, OrbStack or Colima" ;;
    esac
  done
  return 1
}

# --- Clipboard (macOS first; Linux Wayland/X11 work too) --------------------
zh_clip_set() {
  if   (( $+commands[pbcopy] ));  then pbcopy
  elif (( $+commands[wl-copy] )); then wl-copy
  elif (( $+commands[xclip] ));   then xclip -selection clipboard
  else zh_err "No clipboard tool found (pbcopy, wl-copy or xclip)"; return 1
  fi
}

zh_clip_get() {
  if   (( $+commands[pbpaste] ));  then pbpaste
  elif (( $+commands[wl-paste] )); then wl-paste --no-newline
  elif (( $+commands[xclip] ));    then xclip -selection clipboard -o
  else return 1
  fi
}

_zh_hash() {
  if (( $+commands[shasum] )); then shasum -a 256; else sha256sum; fi
}

# <command> | zh_copy_secret [seconds] [label]
# Copies stdin to the clipboard without printing it, then clears the
# clipboard after N seconds (default 30) -- but only if it still holds this
# secret, so copying something newer in the meantime is never wiped.
# Returns 1 (and copies nothing) if stdin is empty, e.g. the command failed.
zh_copy_secret() {
  local secs=${1:-30} label=${2:-Secret} data sum
  data="$(cat)"
  if [[ -z $data ]]; then
    zh_err "Nothing copied (empty result)"
    return 1
  fi
  print -rn -- "$data" | zh_clip_set || return 1
  sum="$(print -rn -- "$data" | _zh_hash)"
  data=""
  zh_info "$label copied (clears in ${secs} s)"
  (
    sleep "$secs"
    [[ "$(zh_clip_get | _zh_hash)" == "$sum" ]] && print -n "" | zh_clip_set
  ) &!
}

# --- Help: `zh` and `zh <helper>` -------------------------------------------
# Each helper file has a line `# zh-description: ...` and defines
# `_zh_help_<name>` to print its commands.
zh() {
  local name f desc mark
  if [[ -z $1 ]]; then
    print "zsh-helpers  (* = loaded; load more via ZSH_HELPERS in ~/.zshrc)"
    for f in "$ZH_ROOT"/helpers/*/*.zsh(N); do
      name=${f:t:r}
      desc=$(sed -n 's/^# zh-description: //p' "$f" | head -1)
      mark=" "; (( ${ZH_LOADED[(Ie)$name]} )) && mark="*"
      printf '  %s %-12s %s\n' "$mark" "$name" "$desc"
    done
    print "Details: zh <helper>    e.g. zh bitwarden"
    return 0
  fi
  name=$1
  if (( $+functions[_zh_help_$name] )); then
    "_zh_help_$name"
  elif [[ -r "$ZH_ROOT/helpers/$name/$name.zsh" ]]; then
    zh_err "'$name' isn't loaded. Add it to ZSH_HELPERS in ~/.zshrc, e.g.:"
    zh_err "  ZSH_HELPERS=(${ZH_LOADED[*]} $name)"
  else
    zh_err "No helper called '$name'. Run: zh"
    return 1
  fi
}
