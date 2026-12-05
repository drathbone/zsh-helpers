# zh-description: Docker + Compose: short commands (dcup, dclogs, dpss...), safe down and prune
#
# Needs: docker (Docker Desktop, OrbStack or Colima on a Mac). Docs: helpers/docker/README.md
#
# All the dc* commands go through `dcrun`, which is `docker compose` in the
# current folder unless you set ZH_DOCKER_COMPOSE, e.g. for one master file:
#   ZH_DOCKER_COMPOSE=(docker compose -f ~/stack/docker-compose.yml)
# ZH_DOCKER sets the docker command itself, e.g. ZH_DOCKER=(sudo docker).

_zh_help_docker() {
  cat <<'EOF'
Docker helpers (docs: helpers/docker/README.md)

Compose (current folder's compose file, or ZH_DOCKER_COMPOSE):
  dcrun <args>          docker compose <args>
  dcup [svc...]         Start/update: up -d --build --remove-orphans
  dcrec [svc...]        Force-recreate containers
  dcdown [svc...]       Stop and remove (asks first if no service is named)
  dcstop / dcstart / dcrestart [svc...]
  dcpull [svc...]       Pull newer images (then dcup to use them)
  dclogs [svc...]       Follow logs (last 50 lines)

Containers:
  dps                   All containers (running and stopped)
  dpss                  Tidy table: name, state, status, image (sorted)
  dlogs <name>          Follow one container's logs (last 50 lines)
  dexec <name> [cmd]    Run a command in a container (default: a shell)
  dips                  Container IP addresses
  ddf                   Docker disk usage
  dprune [--all]        Clean up unused containers/networks/images (asks first;
                        --all also removes unused images). Never touches volumes.
EOF
}

# Run docker / docker compose as configured. Accepts arrays or plain strings.
_dk() {
  if (( ${#ZH_DOCKER} == 0 )); then docker "$@"
  elif [[ ${(t)ZH_DOCKER} == array* ]]; then "${ZH_DOCKER[@]}" "$@"
  else ${=ZH_DOCKER} "$@"
  fi
}

dcrun() {
  zh_require docker || return 1
  if (( ${#ZH_DOCKER_COMPOSE} == 0 )); then _dk compose "$@"
  elif [[ ${(t)ZH_DOCKER_COMPOSE} == array* ]]; then "${ZH_DOCKER_COMPOSE[@]}" "$@"
  else ${=ZH_DOCKER_COMPOSE} "$@"
  fi
}

dcup()      { dcrun up -d --build --remove-orphans "$@"; }
dcrec()     { dcrun up -d --force-recreate --remove-orphans "$@"; }
dcstop()    { dcrun stop "$@"; }
dcstart()   { dcrun start "$@"; }
dcrestart() { dcrun restart "$@"; }
dcpull()    { dcrun pull "$@"; }
dclogs()    { dcrun logs -tf --tail=50 "$@"; }

# dcdown with no service named takes down the whole project: confirm first.
dcdown() {
  local a named=0
  for a in "$@"; do [[ $a != -* ]] && named=1; done
  if (( ! named )); then
    print -n "Stop and remove ALL services in this compose project? [y/N] "
    read -q || { print; zh_info "Cancelled"; return 1; }
    print
  fi
  dcrun down --remove-orphans "$@"
}

dps() { zh_require docker || return 1; _dk ps -a "$@"; }

dpss() {
  zh_require docker || return 1
  _dk ps -a --format 'table {{.Names}}\t{{.State}}\t{{.Status}}\t{{.Image}}' "$@" |
    awk 'NR == 1 { print; fflush(); next } { print | "sort" }'
}

dlogs() {
  [[ -z $1 ]] && { zh_err "Usage: dlogs <container>   (names: dpss)"; return 1; }
  zh_require docker || return 1
  _dk logs -tf --tail=50 "$@"
}

# dexec <name> [cmd...]: with no command, opens bash if the container has it, else sh.
dexec() {
  [[ -z $1 ]] && { zh_err "Usage: dexec <container> [command]   (names: dpss)"; return 1; }
  zh_require docker || return 1
  local name=$1; shift
  if (( $# )); then
    _dk exec -ti "$name" "$@"
  else
    _dk exec -ti "$name" sh -c 'command -v bash >/dev/null 2>&1 && exec bash || exec sh'
  fi
}

dips() {
  zh_require docker || return 1
  local ids
  ids=(${(f)"$(_dk ps -q)"})
  (( ${#ids} )) || { zh_info "No running containers"; return 0; }
  {
    print -r -- $'NAME\tIP(s)'
    _dk inspect -f '{{.Name}}{{"\t"}}{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' "${ids[@]}" |
      sed 's#^/##' | sort
  } | awk -F '\t' '{ printf "%-32s %s\n", $1, $2 }'
}

ddf() { zh_require docker || return 1; _dk system df "$@"; }

# dprune [--all]: docker's own prune, which lists what it removes and asks.
# Volumes (your data) are never included; remove those deliberately yourself.
dprune() {
  zh_require docker || return 1
  _dk system df
  print
  if [[ $1 == --all ]]; then _dk system prune -a; else _dk system prune; fi
}
