# Write to GitHub as wolfstarbot with ghbot

`ghbot` runs the GitHub CLI as the `wolfstarbot` account, for `wolfstar-project` repositories only.
Use it to open a pull request or push a review reply under the bot's name while your own `gh` login stays yours.
[agent-gh](agent-gh.md) is the read-only twin for public data.

Before forwarding a command, `ghbot` asks GitHub which user owns the credential. It stops unless GitHub confirms `wolfstarbot`, including when the lookup fails. It never falls back to your normal `gh` account or an inherited token.

```text
ghbot pr create ...
ghbot -R wolfstar-project/wolfstar.rocks pr view 829
ghbot whoami
```

## Install

Bash and WSL:

```bash
scripts/setup-ghbot.sh
```

PowerShell 7:

```powershell
pwsh -File scripts/setup-ghbot.ps1
```

Each script copies `ghbot` to `~/.local/share/wolfstar-agent-kit` and adds one marked block to your profile (`~/.bashrc`, or the PowerShell profile).
Running it again replaces the block. `--uninstall` (`-Uninstall`) removes the block and the copy.
`--profile FILE` (`-ProfilePath FILE`) edits another profile. The first run keeps the old profile as `<profile>.bak-before-ghbot`.
The interactive installer asks how to authenticate. For unattended setup, choose `--auth gh|1password` in Bash or `-Auth gh|1password` in PowerShell. Without a choice, an unattended run preserves the installed mode or defaults to 1Password for a first install. Open a new shell afterwards.

### Without 1Password

Install the [GitHub CLI](https://cli.github.com), select `gh` in setup, then run:

```text
ghbot login
ghbot whoami
```

In the browser, authorize the login as `wolfstarbot`, not your personal account. `ghbot whoami` must print `wolfstarbot`. The login uses a separate configuration directory for the bot, sets its Git protocol to SSH, and does not upload or generate an SSH key. GitHub CLI uses its normal OS credential store when available and may save the token in the separate config directory if no credential store is available. If you do not want that fallback, use 1Password instead.

### With 1Password

Select `1password`. Install and unlock the [1Password CLI](https://developer.1password.com/docs/cli); the Windows `op.exe` also works from WSL. Store the bot's token in the configured item and field, then run `ghbot whoami`. `ghbot` reads the token only for that invocation.

## Repository selection

`ghbot` uses `-R`, `--repo`, or `--repo=` if present; otherwise it checks `GH_REPO`, falling back to `origin`. It pins the validated repository for the command, ignores inherited `GH_HOST`, and rejects repeated selectors, an unrecognized repository, or a non-GitHub.com selector or an owner outside the configured organization before fetching the credential. `whoami` and `login` work outside a checkout, but do not forward repository commands.

The kit's `ghbot-routing` Hook enforces the other half: it denies a plain `gh` write on a `wolfstar-project` repository and names `ghbot`. It reads the repository from `-R`, `--repo`, `GH_REPO`, a `repos/OWNER/...` API path, or the `origin` remote of the working directory. Reads stay with `agent-gh`.

This is a convenience check, not an API allowlist: for example, an explicit `gh api` path is still governed by the credential's permissions.

| Variable                    | Default                                                         | Meaning                     |
| --------------------------- | --------------------------------------------------------------- | --------------------------- |
| `WOLFSTAR_GHBOT_AUTH`       | `1password` without an installed choice                         | `gh` or `1password`         |
| `WOLFSTAR_GHBOT_CONFIG_DIR` | `$XDG_CONFIG_HOME/wolfstar-ghbot` or `~/.config/wolfstar-ghbot` | Separate GitHub CLI profile |
| `WOLFSTAR_GHBOT_OWNER`      | `wolfstar-project`                                              | The only owner it allows    |
| `WOLFSTAR_GHBOT_OP_ITEM`    | `github-wolfstar-personal-token`                                | The 1Password item          |
| `WOLFSTAR_GHBOT_OP_FIELD`   | `credenziale`                                                   | The field with the token    |
| `WOLFSTAR_GHBOT_HOME`       | `~/.local/share/wolfstar-agent-kit`                             | Where the setup copies it   |

Uninstalling the wrapper keeps the separate GitHub CLI profile and its credential so setup can be rerun without another login.

## Push over SSH as wolfstarbot

SSH authenticates Git transport, not the GitHub API calls that open PRs. Either credential mode can be paired with the bot's SSH key. Configure it under an alias in `~/.ssh/config`:

```text
Host github-wolfstarbot
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519_wolfstarbot_auth
  IdentitiesOnly yes
```

Use the path to your existing local bot key, never your personal key. If using the 1Password SSH agent instead, point `IdentityFile` at the matching public key. From a WolfStar checkout (example: `wolfstar.rocks`):

```sh
ssh -T git@github-wolfstarbot
git remote set-url --push origin git@github-wolfstarbot:wolfstar-project/wolfstar.rocks.git
git remote -v
```

GitHub should greet `wolfstarbot`. This changes only the push URL. Push the branch explicitly with `git push` before opening a PR with `ghbot`; keep reviews and approvals in your personal account.

## Tests

`pnpm test:ghbot` runs both shells over one table of cases with a fake `op` and a fake `gh`, and runs both installers against a temporary profile.
The bash cases run where bash is the system shell. The PowerShell cases run wherever `pwsh` is installed, and fail in CI when it is not.
