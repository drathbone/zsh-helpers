# zsh-helpers loader. In ~/.zshrc:
#
#   ZSH_HELPERS=(bitwarden)          # the helpers you want
#   source ~/.zsh-helpers/load.zsh   # wherever you cloned the repo
#
# Then run `zh` to see what's available and loaded.

typeset -g ZH_ROOT="${${(%):-%x}:A:h}"
typeset -ga ZH_LOADED=()

source "$ZH_ROOT/lib/common.zsh"

() {
  local name file
  for name in "${ZSH_HELPERS[@]}"; do
    file="$ZH_ROOT/helpers/$name/$name.zsh"
    if [[ -r $file ]]; then
      source "$file" && ZH_LOADED+=("$name")
    else
      print -ru2 -- "zsh-helpers: no helper called '$name' (run: zh)"
    fi
  done
}
