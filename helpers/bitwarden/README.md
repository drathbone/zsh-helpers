# bitwarden: Bitwarden / Vaultwarden from the command line

Find items and copy passwords, notes and TOTP codes to the clipboard,
without the secret ever appearing on screen. Works with **Bitwarden**
(cloud) and **Vaultwarden** (self-hosted), through the official Bitwarden
CLI (`bw`).

## Setup (once per Mac)

1. Install the tools:
   ```bash
   brew install bitwarden-cli jq
   ```
2. **Self-hosted (Vaultwarden) or Bitwarden EU only:** tell `bw` where your
   server is. Skip this for the standard Bitwarden cloud (bitwarden.com).
   ```bash
   bw config server https://vault.example.com     # your Vaultwarden address
   bw config server https://vault.bitwarden.eu    # Bitwarden EU cloud
   ```
3. Log in (email, master password, then your two-step code if you use one).
   You stay logged in on this machine until `bw logout`.
   ```bash
   bw login
   ```
4. Add `bitwarden` to `ZSH_HELPERS` in `~/.zshrc` (see the main
   [README](../../README.md)) and open a new terminal.

## Everyday use

```bash
bwu                 # unlock this terminal: asks for your master password
bws github          # find items: name, username, ID (no secrets shown)
bwp "GitHub"        # copy that item's password; paste it where needed
bwl                 # lock when you're done
```

## Commands

| Command | Does | Clipboard clears after |
|---|---|---|
| `bwu` | Unlock this terminal (master password), then sync | |
| `bwl` | Lock again | |
| `bws <text>` | Find items whose name contains the text (any case): name, username, ID | |
| `bwp <name or ID>` | Copy the password | 30 s |
| `bwn <name or ID>` | Copy the notes | 30 s |
| `bwt <name or ID>` | Copy the current TOTP (authenticator) code | 30 s |
| `bwgen [length]` | Generate a random password, default 24 characters | 60 s |
| `bwphrase [words]` | Generate a passphrase, default 4 words (e.g. `Correct-Horse-Battery-Staple7`) | 60 s |

`bwgen` and `bwphrase` work without unlocking. Run `zh bitwarden` for a
reminder at any time.

### Names and IDs

`bwp`, `bwn` and `bwt` need the item's **exact** name (any case), or its ID
from `bws`. This is deliberate: plain `bw get password ui.com` matches
*parts* of names and web addresses, so it can find several items and fail.

```bash
$ bws ui.com
account.ui.com   someone       fb2a0b1c-ffe3-492a-a5c6-8c63806e02da
ui.com           me@home.org   d4727790-2979-4b48-b55f-145220626be2
$ bwp ui.com                                   # exact name: works
$ bwp d4727790-2979-4b48-b55f-145220626be2      # ID: always works
```

If two items have the same name, use the ID.

## More you can do with `bw` directly

Use these when a secret should go straight to where it's needed:

```bash
bw get password <ID> | ssh myserver 'sudo tee /etc/app/secret >/dev/null'   # to a server
bw get username <ID>                                                        # shows the username
bw sync                                                                     # pull changes made in the app
```

Add text to an existing note (keep `>/dev/null`: `bw edit` prints the whole
item, secrets included):
```bash
ID="$(bw get item "<name>" | jq -r .id)"
bw get item "$ID" | jq --arg add $'\n*****\nnew text\n*****' '.notes += $add' \
  | bw encode | bw edit item "$ID" >/dev/null
```

## Safety

- **The session key is a secret.** `bwu` keeps it out of your screen and
  shell history. If it is ever shown or pasted anywhere, run `bwl`: locking
  invalidates it.
- Don't run `bw get item` or `bw list items` on their own: they print the
  whole item, secrets included. Pipe them through `jq` to pick out
  non-secret fields, as `bws` does.
- Lock (`bwl`) when you're done. Each unlock makes a new session key.
- A TOTP key stored in the same vault as the password means anyone in your
  vault has both login steps. For your most important accounts (including
  the password manager itself), keep the second step on a security key or a
  separate authenticator app.

## Troubleshooting

| Message | Meaning / fix |
|---|---|
| `Vault locked - run bwu first` | This terminal isn't unlocked (each terminal unlocks separately). |
| `No item named exactly "x"` | Check the name with `bws x`, or use the ID. |
| `2 items named "x"` | Use the ID from `bws x`. |
| `Nothing copied (empty result)` | The item has no password / notes / TOTP key, or `bw` failed (its message is shown above). |
| Old values after editing in the app | Run `bw sync` (or `bwl` then `bwu`, which syncs). |
| `You are not logged in` | Run `bw login` (once per machine). |
| A paste comes out empty | The clipboard was cleared on schedule; copy again. |
