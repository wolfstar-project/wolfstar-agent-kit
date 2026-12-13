# Pulld defaults

[Pulld](https://github.com/harlan-zw/pulld) reviews pull requests from GitHub Actions.
Its relay and daemon run on infrastructure that Wolfstar owns.
Pulld has no default relay URL. This repository stays inactive until Wolfstar sets one.

## Repository `.pulld.yaml`

The root `.pulld.yaml` sets `autoMergeLabel: wolfstar-agent-auto-merge`.
This keeps Pulld aligned with `wolfstar-github-agent` and [auto-merge.md](auto-merge.md).
Label safety rules and protected paths stay in [auto-merge.md](auto-merge.md).

## Enable Pulld

1. Deploy the relay Worker from `harlan-zw/pulld`, in `relay/`.
2. Set `PULLD_DAEMON_TOKEN` and `PULLD_OIDC_ALLOWED_OWNERS=wolfstar-project` on the relay.
3. On the host, run `pulld init --relay <relay-url>`.
4. Create a GitHub App. Add `PULLD_APP_PRIVATE_KEY` and `PULLD_GITHUB_TOKEN` as repository secrets.
5. Set `PULLD_RELAY_URL` as a repository or organization variable.

Until step 5 is done, both Pulld workflows skip their job.

## GitHub Actions variables

| Variable            | Value                                               | Used by                                                                  |
| ------------------- | --------------------------------------------------- | ------------------------------------------------------------------------ |
| `PULLD_RELAY_URL`   | The Wolfstar relay URL                              | `.github/workflows/pulld.yml`, `.github/workflows/pulld-automations.yml` |
| `PULLD_FLEET_REPOS` | Comma separated `wolfstar-project/...` repositories | Pulld fleet workflows and `pulld digest`                                 |

## Host profile

Keep the relay URL and host secret in `~/.config/pulld/bridge.env`. Never commit it.
Set the driver order in `~/.config/pulld/profile.yaml`:

```yaml
defaultAgent: auto
driverOrder:
  - claude
  - codex
  - opencode
```
