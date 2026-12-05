# Security

These helpers run in your shell and some of them handle secrets (password
manager items, AWS keys), so security problems matter.

## Reporting a problem

Please **don't open a public issue** for a security problem. Instead,
report it privately: on this repository's page, go to the **Security** tab
→ **Report a vulnerability**. You'll get a reply as soon as possible.

Examples of what to report:

- a helper printing, logging or leaving behind a secret it should only
  copy or pipe (e.g. in the terminal, shell history, a file, or an
  exported variable);
- the clipboard not being cleared when it should be;
- input that could make a helper run unintended commands;
- anything in the repo that looks like a real secret, hostname or account
  ID.

## What the helpers promise

- **No secrets are stored in this repository.**
- **Helpers never print secrets**: they copy them to the clipboard (cleared
  automatically) or pass them down a pipe.
- Temporary credentials (e.g. AWS MFA/role keys) live only in the current
  terminal's environment and are cleared by the helper's "off" command
  (e.g. `awsoff`).
- Every change is checked automatically, including a gitleaks secret scan.

## Supported versions

Only the latest version on `main` is supported. Update with
`git -C ~/.zsh-helpers pull`.
