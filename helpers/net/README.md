# net: networking checks for the command line

Quick answers to everyday network questions: what's my IP, what does DNS
say, what's listening, can I reach that port, is that certificate about to
expire, why is that site slow.

## Setup

Nothing to install on a Mac: everything it uses (`curl`, `dig`, `openssl`,
`nc`, `lsof`, `traceroute`) comes with macOS. Optional: `brew install mtr`
for the live route view (`trace <host> -m`).

Add `net` to `ZSH_HELPERS` in `~/.zshrc` (see the main
[README](../../README.md)) and open a new terminal.

## Commands

| Command | Answers |
|---|---|
| `myip` | My public IPv4 and IPv6 address (as the internet sees me) |
| `localip` | My IP on the local network, and which interface (e.g. `en0` Wi-Fi) |
| `gateway` | My default router |
| `dnsq <name> [type] [@server]` | What does DNS say? Shows the answer and which DNS server gave it |
| `flushdns` | Clear the Mac's DNS cache (asks for your password) |
| `ports [port] [-a]` | What's listening on this Mac, and which program |
| `portcheck <host> <port…>` | Can I reach this port? (3-second timeout each) |
| `trace <host> [-m]` | Which route do packets take? |
| `certcheck <host[:port]>` | Which TLS certificate does it present, and when does it expire? |
| `httpcheck <url>` | Status code, redirects, and where the time goes |

Run `zh net` for a reminder at any time.

## Examples

**DNS:**
```bash
dnsq example.com                 # A record, from your normal DNS server
dnsq example.com MX              # mail servers
dnsq example.com A @1.1.1.1      # ask Cloudflare's DNS instead
dnsq example.com A @8.8.8.8      # ...or Google's: compare answers
flushdns                         # after changing DNS, clear the cache
```
Different answers from your normal server and `@1.1.1.1` usually mean a
local DNS override, an ad-blocker, or a change that hasn't spread yet.

**Is it listening / can I reach it?**
```bash
ports                            # everything you're running that listens
ports 3000                       # what's using port 3000?
ports -a                         # all users' programs too (uses sudo)
portcheck db.example.com 5432    # can I reach the database?
portcheck example.com 22 80 443  # several ports at once
```
`OPEN` means something accepted the connection. `CLOSED` covers "refused"
(host up, nothing on that port) and "timed out" (often a firewall).

**Certificates and websites:**
```bash
certcheck example.com            # port 443
certcheck mail.example.com:993   # any TLS port
httpcheck example.com            # https:// is added if you leave it off
```
`certcheck` warns when fewer than 14 days are left. In `httpcheck`'s
timings, a big **DNS** number points at DNS, a big **connect** at the
network, and a big gap between **TLS** and **first byte** at the server
itself.

**Route:**
```bash
trace example.com                # traceroute, one probe per hop
trace example.com -m             # live, updating view (mtr, uses sudo)
```
Lines of `*` are routers that don't answer traceroute; that's normal unless
everything after them is `*` too.

## Notes

- `myip` asks `ifconfig.me` (one HTTPS request each for IPv4 and IPv6).
  "IPv6: none" is normal on many networks.
- `ports` without `-a` only sees your own programs (macOS hides other
  users' sockets without sudo).
- On a VPN, `localip` and `gateway` may show the VPN interface: that's
  where your traffic is going.

## Troubleshooting

| Problem | Fix |
|---|---|
| `No active network connection` | No default route: Wi-Fi/Ethernet is off or not connected. |
| `myip` says "none (or no internet)" | No internet, or `ifconfig.me` is blocked (some corporate networks). |
| `No certificate from host:port` | Not a TLS port, the host isn't reachable (`portcheck` it), or it needs a client certificate. |
| `portcheck` always `CLOSED` on a VPN/office network | A firewall may block outbound ports. Try from another network to compare. |
| `trace -m` asks for a password | `mtr` needs root on macOS; that's expected. |
