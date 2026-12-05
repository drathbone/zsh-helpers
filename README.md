# zsh-helpers

Small, well-documented zsh helpers for everyday command-line work. Pick only
the ones you want; no framework (oh-my-zsh etc.) needed. Written for macOS
first; most work on Linux too.

| Helper | What it does | Docs |
|---|---|---|
| `aws` | AWS CLI: switch profiles (with a fuzzy picker), MFA sessions, assume roles, SSO sign-in, prompt segment (Powerlevel10k or any prompt) | [helpers/aws](helpers/aws/README.md) |
| `bitwarden` | Bitwarden / Vaultwarden CLI: find items, copy passwords, notes and TOTP codes to the clipboard (auto-cleared), generate passwords | [helpers/bitwarden](helpers/bitwarden/README.md) |
| `docker` | Docker + Compose: short commands (`dcup`, `dclogs`, `dpss`, `dexec`…), with confirmation on the ones that take everything down | [helpers/docker](helpers/docker/README.md) |
| `net` | Networking: public/local IP, DNS lookups and flush, listening ports, port reachability, TLS certificate expiry, HTTP timings, traceroute | [helpers/net](helpers/net/README.md) |

## Quick start (2 minutes)

1. Clone the repo:
   ```bash
   git clone https://github.com/drathbone/zsh-helpers.git ~/.zsh-helpers
   ```
2. Add two lines to the end of `~/.zshrc`, listing the helpers you want:
   ```bash
   ZSH_HELPERS=(bitwarden aws docker)
   source ~/.zsh-helpers/load.zsh
   ```
3. Open a new terminal (or run `source ~/.zshrc`), then:
   ```bash
   zh              # list helpers; * marks the ones loaded
   zh bitwarden    # the commands one helper gives you
   ```
4. Follow the **Setup** section of each helper's README (e.g. install the
   tool it wraps).

To add or remove a helper later, edit the `ZSH_HELPERS` list (e.g.
`ZSH_HELPERS=(docker)` for just one) and open a new terminal.

## Updating

```bash
git -C ~/.zsh-helpers pull
```
Then open a new terminal.

## Removing

Delete the two lines from `~/.zshrc`, then `rm -rf ~/.zsh-helpers`.

## Using just one helper

You don't have to take everything: only the helpers in `ZSH_HELPERS` are
loaded. If you'd rather not clone the repo, copy `lib/common.zsh` plus the
helper's folder, keeping the same layout, and `source` the helper file
after `common.zsh`.

## Safety

- **No secrets in this repo, ever.** Helpers read secrets from the tools
  they wrap (e.g. your password manager) at the moment you use them.
- **Helpers never print secrets.** They copy them to the clipboard, which
  is cleared automatically after a short time (only if it still holds that
  secret, so it never wipes something you copied since), or pass them
  straight down a pipe.
- Read a helper before you load it. Each is a single, commented file.
- Found a security problem? Please report it privately: see
  [SECURITY.md](SECURITY.md).

## Requirements

- zsh (the default shell on macOS)
- macOS clipboard (`pbcopy`); on Linux, `wl-copy` or `xclip`
- Whatever each helper wraps; its README says, and the helper tells you
  what's missing (and how to install it) when you first use it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md): how a helper is laid out, naming,
help text and the checks run on every push.

## Licence

[MIT](LICENSE): use, copy and change freely.
