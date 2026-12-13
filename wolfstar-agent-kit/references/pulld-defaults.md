# Pulld defaults

[Pulld](https://github.com/harlan-zw/pulld) reviews pull requests from GitHub Actions.
Its relay and daemon run on infrastructure that Wolfstar owns.
Pulld has no default relay URL. This repository stays inactive until Wolfstar sets one.

## Repository `.pulld.yaml`

The root `.pulld.yaml` sets `autoMergeLabel: wolfstar-agent-auto-merge`.
This keeps Pulld aligned with `wolfstar-github-agent` and [auto-merge.md](auto-merge.md).
Label safety rules and protected paths stay in [auto-merge.md](auto-merge.md).

## Enable Pulld

The Wolfstar relay runs at `https://pulld-relay.redstar071.workers.dev`.

1. Clone `harlan-zw/pulld`. The relay imports files from the repository root, so a partial copy of `relay/` does not build.
2. In `relay/`, run `pnpm install`, then `pnpm exec wrangler login`.
3. Run `pnpm run deploy`. Do not run `pnpm deploy`: that is a different pnpm command and fails outside a workspace.
4. Set the relay secrets with `pnpm exec wrangler secret put`:
   - `PULLD_DAEMON_TOKEN`: a random token, for example from `openssl rand -hex 32`.
   - `PULLD_OIDC_ALLOWED_OWNERS`: `wolfstar-project`.
5. Check `curl <relay-url>/health`. It returns `connectedWorkers: 0` until a daemon connects.
6. On the host, run `pulld init --relay <relay-url>`, then `pulld start`.
7. Add GitHub credentials. Use the GitHub App: set the `PULLD_APP_ID` variable and the `PULLD_APP_PRIVATE_KEY` secret. `PULLD_GITHUB_TOKEN` is optional and only changes which user the comments come from.
8. Set `PULLD_RELAY_URL` as a repository or organization variable.

Until step 8 is done, both Pulld workflows skip their job.

## GitHub Actions variables

| Variable            | Value                                               | Used by                                                                  |
| ------------------- | --------------------------------------------------- | ------------------------------------------------------------------------ |
| `PULLD_RELAY_URL`   | `https://pulld-relay.redstar071.workers.dev`        | `.github/workflows/pulld.yml`, `.github/workflows/pulld-automations.yml` |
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
