# zh-description: Networking: my IPs, DNS lookups + flush, listening ports, port/TLS/HTTP checks, traceroute
#
# macOS first (uses route, ipconfig, dscacheutil); most also work on Linux.
# Needs: curl, dig, openssl, nc, lsof (all built into macOS). Optional: mtr.
# Docs: helpers/net/README.md

zmodload -F zsh/datetime p:EPOCHREALTIME p:EPOCHSECONDS b:strftime 2>/dev/null

_zh_help_net() {
  cat <<'EOF'
Network helpers (docs: helpers/net/README.md)

  myip                        Public IPv4 and IPv6 address
  localip                     This Mac's IP on the active interface (+ interface name)
  gateway                     Default router
  dnsq <name> [type] [@dns]   DNS lookup, shows which server answered (e.g. dnsq example.com MX @1.1.1.1)
  flushdns                    Clear the macOS DNS cache (asks for your password)
  ports [port] [-a]           What's listening locally, and which program (-a: all users, uses sudo)
  portcheck <host> <port...>  Can I reach host:port? (3 s timeout each)
  trace <host> [-m]           Route to a host (traceroute; -m: live view with mtr, uses sudo)
  certcheck <host[:port]>     TLS certificate: names, issuer, expiry, days left
  httpcheck <url>             HTTP status, redirects and timings
EOF
}

_net_default_if() {
  if (( $+commands[route] )) && route -n get default >/dev/null 2>&1; then
    route -n get default 2>/dev/null | awk '/interface:/ { print $2; exit }'
  elif (( $+commands[ip] )); then
    ip route show default 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "dev") { print $(i+1); exit } }'
  fi
}

myip() {
  zh_require curl || return 1
  local v4 v6
  v4=$(curl -4 -fsS --max-time 5 https://ifconfig.me 2>/dev/null)
  v6=$(curl -6 -fsS --max-time 5 https://ifconfig.me 2>/dev/null)
  # Only believe answers of the right kind (a proxy or VPN can return IPv4 to an IPv6 request).
  [[ $v4 == <->.<->.<->.<-> ]] || v4=""
  [[ $v6 == *:* ]] || v6=""
  print -r -- "IPv4: ${v4:-none (or no internet)}"
  print -r -- "IPv6: ${v6:-none}"
}

localip() {
  local ifc addr
  ifc=$(_net_default_if)
  [[ -z $ifc ]] && { zh_err "No active network connection (no default route)"; return 1; }
  if (( $+commands[ipconfig] )); then
    addr=$(ipconfig getifaddr "$ifc" 2>/dev/null)
  else
    addr=$(ip -4 -o addr show dev "$ifc" 2>/dev/null | awk '{ sub(/\/.*/, "", $4); print $4; exit }')
  fi
  print -r -- "${addr:-no IPv4 address} ($ifc)"
}

gateway() {
  local gw
  if (( $+commands[route] )) && route -n get default >/dev/null 2>&1; then
    gw=$(route -n get default 2>/dev/null | awk '/gateway:/ { print $2; exit }')
  elif (( $+commands[ip] )); then
    gw=$(ip route show default 2>/dev/null | awk '{ print $3; exit }')
  fi
  print -r -- "${gw:-no default gateway}"
}

# dnsq <name> [type] [@server]: answers plus the server that gave them.
dnsq() {
  [[ -z $1 ]] && { zh_err "Usage: dnsq <name> [type] [@server]   e.g. dnsq example.com MX @1.1.1.1"; return 1; }
  zh_require dig || return 1
  local out answers server
  out=$(dig "$@" +noall +answer +stats 2>&1) || { print -r -- "$out" >&2; return 1; }
  answers=$(print -r -- "$out" | grep -v '^;' | grep -v '^$')
  server=$(print -r -- "$out" | sed -n 's/^;; SERVER: \([^#(]*\).*/\1/p' | head -1)
  print -r -- "${answers:-(no answer)}"
  [[ -n $server ]] && print -r -- "-- answered by $server"
  [[ -n $answers ]]
}

flushdns() {
  if (( $+commands[dscacheutil] )); then
    sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder && zh_info "DNS cache flushed"
  elif (( $+commands[resolvectl] )); then
    sudo resolvectl flush-caches && zh_info "DNS cache flushed"
  else
    zh_err "Don't know how to flush DNS on this system"; return 1
  fi
}

# ports [port] [-a]: listening TCP ports with the owning program.
ports() {
  zh_require lsof || return 1
  local port="" all=0 a
  for a in "$@"; do
    case $a in
      -a) all=1 ;;
      <->) port=$a ;;
      *) zh_err "Usage: ports [port] [-a]"; return 1 ;;
    esac
  done
  local -a cmd=(lsof -nP "-iTCP${port:+:$port}" -sTCP:LISTEN)
  (( all )) && cmd=(sudo "${cmd[@]}")
  local out
  out=$("${cmd[@]}" 2>/dev/null)
  if [[ -z $out ]]; then
    zh_info "Nothing listening${port:+ on port $port}"
    (( all )) || zh_info "(only your own programs are shown; ports -a shows all, using sudo)"
    return 1
  fi
  print -r -- "$out" | awk 'NR == 1 { printf "%-20s %-8s %-10s %s\n", "PROGRAM", "PID", "USER", "LISTENING ON"; next }
    { key = $1 FS $2 FS $9; if (!seen[key]++) printf "%-20s %-8s %-10s %s\n", $1, $2, $3, $9 }'
  (( all )) || zh_info "(your own programs only; ports -a shows all, using sudo)"
}

# portcheck <host> <port...>: TCP connect test with a 3 s timeout.
portcheck() {
  if (( $# < 2 )); then
    zh_err "Usage: portcheck <host> <port> [port...]   e.g. portcheck example.com 22 443"
    return 1
  fi
  zh_require nc || return 1
  local host=$1 port start ms rc=0
  # Connect timeout: macOS nc uses -G (its -w doesn't cover connecting);
  # Linux (OpenBSD) nc uses -w.
  local -a tflag=(-w 3)
  [[ $OSTYPE == darwin* ]] && tflag=(-G 3 -w 3)
  shift
  for port in "$@"; do
    start=$EPOCHREALTIME
    if nc -z "${tflag[@]}" "$host" "$port" >/dev/null 2>&1; then
      ms=$(printf '%.0f' $(( (EPOCHREALTIME - start) * 1000 )))
      print -r -- "OPEN     $host:$port  (${ms} ms)"
    else
      print -r -- "CLOSED   $host:$port  (refused, filtered or timed out)"
      rc=1
    fi
  done
  return $rc
}

trace() {
  [[ -z $1 ]] && { zh_err "Usage: trace <host> [-m]"; return 1; }
  local host=$1
  if [[ $2 == -m ]]; then
    zh_require mtr || { zh_err "  (brew install mtr)"; return 1; }
    sudo mtr "$host"
  else
    zh_require traceroute || return 1
    traceroute -w 2 -q 1 "$host"
  fi
}

# certcheck <host[:port]>: what certificate does the server present?
certcheck() {
  [[ -z $1 ]] && { zh_err "Usage: certcheck <host[:port]>   e.g. certcheck example.com"; return 1; }
  zh_require openssl || return 1
  local target=${1#https://}; target=${target%%/*}
  local host=${target%:*} port=443
  [[ $target == *:* ]] && port=${target##*:}
  local pem info end endts days names
  pem=$(openssl s_client -connect "$host:$port" -servername "$host" </dev/null 2>/dev/null |
        sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p')
  [[ -z $pem ]] && { zh_err "No certificate from $host:$port (not TLS, or not reachable)"; return 1; }
  info=$(print -r -- "$pem" | openssl x509 -noout -subject -issuer -enddate)
  names=$(print -r -- "$pem" | openssl x509 -noout -text |
          awk '/Subject Alternative Name/ { getline; gsub(/^[ \t]+|DNS:/, ""); print; exit }')
  end=$(print -r -- "$info" | sed -n 's/^notAfter=//p')
  print -r -- "$info" | sed -n 's/^subject= *//p; s/^issuer= *//p' |
    awk 'NR == 1 { print "Subject:  " $0 } NR == 2 { print "Issuer:   " $0 }'
  print -r -- "Names:    ${names:--}"
  print -r -- "Expires:  $end"
  endts=$(export TZ=UTC; strftime -r '%b %d %H:%M:%S %Y' "${${=end% GMT}}" 2>/dev/null)
  if [[ -n $endts ]]; then
    days=$(( (endts - EPOCHSECONDS) / 86400 ))
    if (( endts < EPOCHSECONDS )); then
      print -r -- "Status:   EXPIRED"; return 1
    elif (( days < 14 )); then
      print -r -- "Status:   expires in $days days - renew soon"
    else
      print -r -- "Status:   OK, $days days left"
    fi
  fi
}

httpcheck() {
  [[ -z $1 ]] && { zh_err "Usage: httpcheck <url>   e.g. httpcheck https://example.com"; return 1; }
  zh_require curl || return 1
  local url=$1
  [[ $url != *://* ]] && url="https://$url"
  curl -sS -o /dev/null -L --max-time 15 -w \
'Status:     %{http_code}
Final URL:  %{url_effective}
Redirects:  %{num_redirects}
Timings:    DNS %{time_namelookup}s  connect %{time_connect}s  TLS %{time_appconnect}s  first byte %{time_starttransfer}s  total %{time_total}s
' "$url"
}
