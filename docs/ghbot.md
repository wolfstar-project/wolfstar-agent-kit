# Write to GitHub as wolfstarbot with ghbot

`ghbot` runs the GitHub CLI as the `wolfstarbot` account, for `wolfstar-project` repositories only.
Use it to open a pull request or push a review reply under the bot's name while your own `gh` login stays yours.
[agent-gh](agent-gh.md) is the read-only twin for public data.

Each call reads the token from 1Password, hands it to that one `gh` command as `GH_TOKEN`, and forgets it.
Nothing is written to disk, and the `gh` account you are signed in as does not change.

```text
ghbot pr create ...
ghbot -R wolfstar-project/wolfstar.rocks pr view 829
ghbot whoami
```

`ghbot whoami` prints the login the token belongs to. It should say `wolfstarbot`.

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
Open a new shell afterwards.

## What it refuses

`ghbot` names the repository before it reads the token. It takes the owner from `-R`, `--repo` or `--repo=`, and otherwise from `origin` of the current directory.
Any owner other than `wolfstar-project`, a directory that is not a repository, and a repository it cannot name all stop with an error, and 1Password is never asked.
`ghbot whoami` is the only call that skips the check.

Without `-R`, `ghbot` also sets `GH_REPO` to the repository of `origin` for that call. `gh` otherwise prefers a remote named `upstream`, so a fork of another owner's repository would send `ghbot pr view` there. A `GH_REPO` already in your environment is checked instead of `origin`.

The check reads the repository, not an API path: `ghbot api repos/other/x` from inside a `wolfstar-project` checkout passes it.
The token's own permissions are the limit there.

## Prerequisites

- The [GitHub CLI](https://cli.github.com) and the [1Password CLI](https://developer.1password.com/docs/cli) (`op`), signed in and unlocked. In WSL, the Windows `op.exe` works too.
- A 1Password item holding the bot's token. By default it is the item `github-wolfstar-personal-token`, field `credenziale`.

| Variable                  | Default                             | Meaning                   |
| ------------------------- | ----------------------------------- | ------------------------- |
| `WOLFSTAR_GHBOT_OWNER`    | `wolfstar-project`                  | The only owner it allows  |
| `WOLFSTAR_GHBOT_OP_ITEM`  | `github-wolfstar-personal-token`    | The 1Password item        |
| `WOLFSTAR_GHBOT_OP_FIELD` | `credenziale`                       | The field with the token  |
| `WOLFSTAR_GHBOT_HOME`     | `~/.local/share/wolfstar-agent-kit` | Where the setup copies it |

## Push over SSH as wolfstarbot

`ghbot` covers the GitHub API. A `git push` as the bot needs the bot's SSH key.
With the key in the 1Password SSH agent, point a `Host` alias at it and use that alias as the remote:

```text
Host github-wolfstarbot
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_ed25519_wolfstarbot.pub
  IdentitiesOnly yes
```

`IdentityFile` names the public key, so the agent signs with the matching private key.
On Windows, the SSH agent is the 1Password pipe, and 1Password may ask you to approve each new session.

## Tests

`pnpm test:ghbot` runs both shells over one table of cases with a fake `op` and a fake `gh`, and runs both installers against a temporary profile.
The bash cases run where bash is the system shell. The PowerShell cases run wherever `pwsh` is installed, and fail in CI when it is not.
