# aws: AWS CLI profiles, MFA and roles

Switch AWS profiles, start an MFA session, assume roles and see in your
prompt which account you're in and how long your session has left. Works
with IAM user access keys + MFA, and with AWS SSO / IAM Identity Center
profiles.

Everything happens **in the current terminal only**: temporary keys go into
environment variables, never into `~/.aws`. Close the terminal, or run
`awsoff`, and they're gone.

## Setup

1. Install the AWS CLI v2, and optionally **fzf** for the profile picker:
   ```bash
   brew install awscli fzf
   ```
2. Your profiles live in `~/.aws/config` and `~/.aws/credentials` as usual
   (`aws configure --profile <name>` creates them). Nothing special is
   needed, except for MFA:
3. **For MFA:** add your MFA device's ARN to the profile in `~/.aws/config`:
   ```ini
   [profile work-dev]
   region = eu-west-2
   mfa_serial = arn:aws:iam::123456789012:mfa/your-device-name
   ```
   Find the ARN in the AWS console: your name (top right) → **Security
   credentials** → **Multi-factor authentication (MFA)**, in the
   *Identifier* column.
4. Add `aws` to `ZSH_HELPERS` in `~/.zshrc` (see the main
   [README](../../README.md)) and open a new terminal.

## Everyday use

**IAM user + MFA:**
```bash
awsp work-dev        # switch to the profile (shows who you are)
awsmfa               # type your 6-digit MFA code (hidden)
aws s3 ls            # ...work as normal...
awsoff               # clear everything when done
```

**SSO / IAM Identity Center profile:**
```bash
awsp sso-dev         # signs you in via the browser if needed
awsoff
```

## Commands

| Command | Does |
|---|---|
| `awsl` | List profiles. `*` marks the current one, `sso` marks SSO profiles |
| `awsp [profile]` | Switch profile: clears any old keys first, then shows who you are. With no profile, opens the picker (below). For SSO profiles, runs `aws sso login` if you're not signed in |
| `awswho` | Profile, account, ARN, user ID, region, and time left on MFA/role |
| `awsmfa [--hours N] [code]` | Start an MFA session for the current profile. Asks for the code (hidden) unless you give it. `--hours` sets the length (AWS allows 1–36, default 12) |
| `awsrole <role> [account-id]` | Assume a role in this account, or another account |
| `awsrole -arn <role-arn>` | Assume a role by its full ARN |
| `awsback` | Drop the last role: back to the keys you had before (no new MFA code) |
| `awsoff` | Clear all AWS keys and the profile from this terminal |
| `awsr [region]` | Show the region; set it for this terminal (`awsr eu-west-1`); `awsr -` clears it |

Run `zh aws` for a reminder at any time.

### The profile picker (fzf)

Type `awsp` on its own to choose a profile from a searchable list:

- **Type** a few letters to filter: they needn't be next to each other,
  so `wdev` finds `work-dev`.
- **↑ / ↓** (or Ctrl-K / Ctrl-J) to move, **Enter** to choose,
  **Esc** (or Ctrl-C) to cancel; nothing changes if you cancel.
- The list shows every profile in `~/.aws/config` and
  `~/.aws/credentials`.

No fzf installed? `awsp` lists the profiles and tells you how to install it;
`awsp <profile>` always works.

### Roles

```bash
awsp work-dev && awsmfa                     # usually MFA first
awsrole ReadOnly                            # role in the same account
awsrole Admin 210987654321                  # role in another account
awsrole -arn arn:aws:iam::210987654321:role/Admin
awsback                                     # back to the MFA session
```

The role session name (seen in CloudTrail) is your user name, prefixed with
your account ID when you cross accounts. Role sessions last 1 hour (AWS
default). `awsback` goes back one step.

## Your prompt

**Powerlevel10k:** add `aws_prompt_info` to
`POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS` (or `..._LEFT_...`) in `~/.p10k.zsh`.
It shows the profile in yellow, or red when expired:

```
work-dev
work-dev (MFA 11h42m)
work-dev › Admin (38m)
work-dev (MFA expired)
```

Tip: p10k's *built-in* `aws` element only shows while you type certain
commands; this one shows whenever a profile is set. Use one or the other.

**Any other prompt:** put this in `~/.zshrc` after loading the helpers:
```bash
setopt PROMPT_SUBST
RPROMPT='$(aws_prompt_info)'
```

## Coming from zsh-aws-plugin

The old command names still work, so scripts and habits keep working:

| Old | New |
|---|---|
| `aws_profiles` | `awsl` (old one still prints plain names) |
| `aws_set_creds <profile>` | `awsp <profile>` |
| `aws_check_creds` | `awswho` |
| `aws_auth_mfa` | `awsmfa` |
| `aws_assume_role ...` | `awsrole ...` |
| `aws_unset_creds` | `awsoff` |

Differences: no `gsed`/`gdate`/coreutils needed; `[default]` is listed;
`awsoff` also clears the saved-key variables the old plugin left behind;
`awsback` and `awsr` are new. Remove the old plugin from `plugins=(...)`
in `~/.zshrc` so the two don't overlap. Your p10k element name
(`aws_prompt_info`) stays the same.

## Safety

- Temporary keys live only in this terminal's environment, which programs
  you start from it can read. `awsoff` when you're done; MFA sessions
  expire on their own.
- Keys saved for `awsback` are *not* exported, so other programs never see
  them; `awsoff` clears them too.
- The MFA code is read hidden and not kept.
- `awsp` always clears old keys first, so you can't accidentally carry one
  account's keys into another.

## Troubleshooting

| Message | Meaning / fix |
|---|---|
| `No mfa_serial set for profile` | Add `mfa_serial` to the profile (Setup step 3). |
| `MFA request failed` | Wrong code, or a code already used: wait for the next one. |
| `Already using temporary keys` | You already have an MFA or role session. `awsp <profile>` to start again. |
| `Credentials not working` | The profile's keys are wrong or expired, or the MFA/role session ran out: `awsp <profile>` then `awsmfa`. |
| `Assume role failed` | Usually the role doesn't trust you, or needs MFA first: `awsmfa`, then retry. |
| Prompt shows nothing | No profile set (`awsp`), or for p10k the element isn't in your prompt list. |
