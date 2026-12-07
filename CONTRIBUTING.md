# Contributing

Thanks for helping. The aim is helpers that anyone can pick up in two
minutes and trust. Small and clear beats clever.

## Layout of a helper

```
helpers/<name>/
├── <name>.zsh     the code (one file)
└── README.md      the docs
```

`<name>` is lower-case, one word (e.g. `bitwarden`, `aws`, `docker`). It is
also what people put in `ZSH_HELPERS`.

## The code file

- **First line:** `# zh-description: <one line>`. `zh` shows it.
- **Define `_zh_help_<name>`**, printing every command with a one-line
  description. `zh <name>` runs it.
- **Short command names with a shared prefix** (`bwp`, `bws` …). Check they
  don't clash with common tools (`type <name>` should say "not found").
- Internal functions start with `_<prefix>_` (e.g. `_bw_id`).
- **Check dependencies when a command runs, not at load time:**
  `zh_require bw jq || return 1`. Loading must stay fast and silent.
- **Never print a secret.** Copy it with `<cmd> | zh_copy_secret <seconds>
  "<label>"`, or send it down a pipe. Never `echo` one.
- Use the shared functions in `lib/common.zsh` (`zh_info`, `zh_err`,
  `zh_require`, `zh_copy_secret`, `zh_clip_set`) rather than calling
  `pbcopy` directly, so helpers work on Linux too.
- Comment the *why*, not the obvious.

## The README

Follow `helpers/bitwarden/README.md`: what it is, **Setup** (numbered,
exact commands), **Everyday use**, a **Commands** table, **Safety**,
**Troubleshooting**. Plain English; assume the reader is new to the tool.
Add the helper to the table in the main README.

## No secrets, ever

No real hostnames, account IDs, usernames, tokens or internal URLs, not
even in examples: use `example.com`, `myserver`, `123456789012`. Every push
is scanned with gitleaks. To scan before you push:

```bash
brew install gitleaks
gitleaks git -v        # whole history
```

## Checks

Every push and pull request runs `.github/workflows/checks.yml`:
1. `zsh -n` syntax check on every `.zsh` file;
2. a smoke test: load every helper and run `zh` and `zh <name>`;
3. gitleaks secret scan.

Run the first two locally with:
```bash
for f in **/*.zsh; do zsh -n "$f" || echo "FAIL $f"; done
zsh -f -c 'ZSH_HELPERS=(${(f)"$(ls helpers)"}); source ./load.zsh; zh'
```

## Maintainer workflow (main is protected)

`main` only changes through a pull request whose checks (**zsh**,
**secrets**) have passed; it can't be pushed to or force-pushed directly.
Merges are squash-only and the branch is deleted automatically.

```bash
git switch main && git pull --ff-only     # start from the latest main
git switch -c <short-topic>               # e.g. add-git-helper
# ...edit, then run the local checks (see "Checks" above)...
git add -A && git commit -m "<what and why>"
git push -u origin HEAD
gh pr create --fill                       # opens the PR from your commit message
gh pr checks --watch                      # wait for zsh + secrets to go green
gh pr merge --squash --delete-branch      # merge, tidy up
git switch main && git pull --ff-only     # back to an up-to-date main
```

**Dependabot pull requests** (weekly, for the GitHub Actions used in
`.github/workflows/`): read the linked release notes, check the checks are
green, then `gh pr merge <number> --squash`. If a new major version changes
how an action is configured, update the workflow in the same PR first.
