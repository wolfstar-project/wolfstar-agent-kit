# AGENTS.md

Agent plugin for Nuxt/Vue/TypeScript workflows. No build step: bash hooks plus markdown skills.

## Commands

```bash
check              # Parallel lint + typecheck + test (installed to ~/.local/bin)
pnpm lint:fix      # Oxlint autofix + Oxfmt
pnpm check:context # Verify installed Agent instructions match agent-context/
pnpm sync:skills   # Sync declared portable Skills through skilld
pnpm check:skills  # Check installed Skills against .skills/skilld.json
pnpm sync:context # Install tracked Claude, Codex, and Antigravity instructions, the worker instructions, the commit-msg hook, the opencode plugin, the Antigravity plugin, and the kit plugin for Claude Code and Codex (Windows: agent-gh only)
pnpm sync:context:hogwild # Install the same on Hogwild; fast-forward its clean ~/pkg checkout first, because Claude Code reads it in place
pnpm test:opencode-hooks # Run the opencode plugin against the real hook scripts
pnpm release patch|minor|major  # Bump version, tag, push (syncs plugin.json, marketplace.json, skill frontmatter)
```

## Architecture

**Dual-directory layout**: the repo root holds workspace tooling (Oxlint, Oxfmt, release script). The actual plugin lives in `wolfstar-agent-kit/`, nested so workspace tooling doesn't collide with the plugin manifest.

**Agent instructions**: `agent-context/context.md` renders to `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, and `~/.gemini/GEMINI.md`. `agent-context/worker.md` installs to `~/.local/share/wolfstar-agent-kit/worker.md` for headless `wolfstar-github-agent` workers. Both mirror the six TypeScript design principles from `wolfstar-agent-kit/skills/ts-design-patterns/SKILL.md`, which `pnpm check:context` verifies.

**Git hook** (`agent-context/git-hooks/commit-msg`): refuses a commit subject that is not Conventional Commits, under `~/pkg` and `~/sites` only. It also refuses a scope the repository's `GLOSSARY.md` retires in its `## Scopes` table, naming the replacement. That table lists retired spellings only, so a repository without one keeps every scope. `pnpm sync:context` installs it to `~/.config/git/hooks/` and points global `core.hooksPath` at that directory. It runs for every provider, because the GitHub agent workers use opencode or codex and never load a Claude Code plugin. A repository that sets `core.hooksPath` locally, through husky for example, overrides it.

**Git hook** (`agent-context/git-hooks/pre-push`): refuses a push when `check` fails, under `~/pkg`, `~/sites`, `~/codes`, and `~/orca/workspaces` only, because `check` runs the repository's scripts. It skips tests, which CI runs. It runs for every provider, and needs no command parsing. `pnpm sync:context` installs it beside `commit-msg`, on Linux only. `{"disabled":["pre-push"]}` in `.claude/hooks.json` turns it off. `pnpm test:pre-push-hook` covers it.

**opencode parity** (`wolfstar-agent-kit/plugins/opencode/wolfstar-hooks.ts`): the same provider gap reaches the tool hooks below. This plugin runs the same bash scripts over the same stdin and stdout contract. It denies a tool call by throwing, which opencode turns into a tool error the model reads. It rewrites a command by mutating `output.args` in place, because opencode hands that same object to the tool. A hook that fails, times out, or is missing logs to stderr and allows the call. It reads its hook list, its order, and its timeouts from the installed `plugin.json`, so it needs no list of its own. Timeouts are seconds, as Claude Code reads them. `pnpm sync:context` installs the scripts to `~/.local/share/wolfstar-agent-kit/hooks/`, the manifest to `~/.local/share/wolfstar-agent-kit/.claude-plugin/plugin.json`, and the plugin to `~/.config/opencode/plugins/wolfstar-hooks.ts`, locally and on Hogwild.

**PowerShell hooks** (`wolfstar-agent-kit/hooks/*.ps1`, `.claude-plugin/plugin.windows.json`): every registered bash hook has a PowerShell 7 twin, plus `check-config.ps1` and `command-text.ps1` for the sourced helpers. `plugin.windows.json` registers them as `pwsh -File "${CLAUDE_PLUGIN_ROOT}/hooks/<name>.ps1"`, in the order and with the timeouts of `plugin.json`, and `powershell-hooks.test.ts` fails when the two drift. `pnpm sync:context` on Windows copies the hooks, the Windows manifest as `plugin.json`, and the opencode plugin to the same `~/.local/share/wolfstar-agent-kit` layout Linux uses. Claude Code on Windows runs them from that directory as the `wolfstar-agent-kit-hooks` plugin. A hook change is two edits: the `.sh` and the `.ps1`. The parity test runs both over one command list. `codex.json` has no Windows twin yet.

**Antigravity** (`wolfstar-agent-kit/plugins/antigravity/`): the same provider gap reaches Antigravity, so its hooks run the same bash scripts through `scripts/antigravity-hook.ts`, with the hook list read from `plugin.json`. `pnpm test:antigravity-hooks` runs it. `pnpm sync:context` installs the plugin to `~/.gemini/config/plugins/wolfstar-agent-kit` and writes `~/.gemini/GEMINI.md`.

**Hook lifecycle** (`wolfstar-agent-kit/hooks/`, wired in `.claude-plugin/plugin.json`):

- `SessionStart`: detect project type (Nuxt module/app, UnJS, Vue, Node), show git info, warn if not pnpm
- `PreToolUse` (Bash): block npm/yarn/npx (`pnpm-only.sh`); block raw `git worktree` mutation and `.claude/worktrees` paths (`wt-only.sh`); keep email read only (`himalaya-read-only.sh`); require the PR skill (`pr-skill-only.sh`); send GitHub writes on `wolfstar-project` repositories through `ghbot` (`ghbot-routing.sh`); block work on an already-merged branch (`merged-branch-guard.sh`); on commit add the commit format (`pre-commit-push.sh`)
- `PostToolUse` (Write|Edit): Oxlint autofix and Oxfmt on the edited file
- `WorktreeCreate` and `WorktreeRemove`: create and remove harness worktrees with `wt` (`wt-worktree-create.sh`, `wt-worktree-remove.sh`), so subagent, background, and Remote Control worktrees never land in `.claude/worktrees`. Create prints only the path on stdout. Remove never forces, so uncommitted work keeps the worktree.
- `PostToolUse` (Bash): append a `command-not-found.sh` install or BSD/GNU flag suggestion to the shell output, once per session per command

`plugin.json` is the only place a hook is registered, except for Codex. It is the source for the Claude, opencode, and Antigravity hooks. `pnpm sync:context` renders `hooks/codex.json` into `~/.codex/hooks.json`, pointing at the installed scripts, and `pnpm test:codex-hooks` keeps its Bash guards equal to the PreToolUse Bash chain here. Keep them out of the Codex plugin: Codex trusts a plugin hook against the whole plugin, so every kit change would switch the guards off until reviewed. `scripts/agent-context-hooks.sh` derives the hook list from it, in manifest order, and the sync script, the drift check, and the opencode plugin all read that derivation. So adding or renaming a hook is one edit to `plugin.json`, plus `hooks/codex.json` for a PreToolUse Bash guard. The opencode plugin maps the events itself: a PreToolUse Bash hook runs before the shell tool, a PostToolUse Write or Edit hook runs after a write, and a PostToolUse Bash hook has its `additionalContext` appended to the shell tool output, because opencode has no context contract. opencode ignores PostToolUseFailure, since its PostToolUse output already carries failures. Files the hooks source, such as `check-config.sh`, are not hooks; the derivation finds them by reading the `source` lines.

**Email access** (`hooks/himalaya-read-only.sh`): the hook grants read access and blocks mail changes, including draft saves and sending. A global setting cannot prove approval of a specific draft. The [email usage skill](wolfstar-agent-kit/skills/email-usage/SKILL.md) documents how to hand an authorized save to Wolfstar. Hogwild also runs Himalaya without a send backend.

**Hook hit log** (`hooks/hit-log.sh`, and `Write-HookHit` in `hooks/check-config.ps1` for Windows): a Hook that denies or rewrites calls `log_hook_hit` once. It appends one JSON line to `${XDG_STATE_HOME:-$HOME/.local/state}/wolfstar-agent-kit/hook-hits.jsonl`, without the command. A failed write never changes the decision. `pnpm hook-hits` counts hits per Hook, surface, and ISO week. A test that runs a Hook sets `XDG_STATE_HOME` to a temporary directory.

**Disable hooks per-project**: `.claude/hooks.json` with `{"disabled": ["oxlint", "oxfmt", "pre-commit-push"]}`

**Workflow** (`.github/workflows/test.yml`): select jobs from changed paths with `scripts/ci-changes.ts`. Executable Markdown runs tests. Code runs lint, typecheck, build, and tests. README, changelog, license, and plan prose skip these jobs. Keep path selection at the job level so required checks report. Use GitHub hosted runners. The test job installs a pinned `wt` for real worktree workflows.

**Two service checkouts**: Hogwild runs the controller from its own clone, and the desktop runs `wolfstar-desktop-agent` from a clone of the same path on the desktop. Both halves of an offloaded turn must speak the same shape, so `pnpm service:hogwild:update` moves both. The nightly update moves Hogwild only: run `pnpm service:hogwild:update` after a merge that touches a paired file (`scripts/hogwild-update-gate.ts` lists them), or pass `--reason 'WHY'`. `DESKTOP_PROTOCOL` in `desktop-protocol.ts` guards the gap. A desktop reporting an older protocol is stood down, and the work stays on Hogwild. Raise that constant whenever the turn or report shape changes.

**Cloudflare Worker** (`packages/wolfstar-github-edge/`): a relay in front of the controller, which runs on Hogwild. It holds no Agent and no state beyond a Queue and an R2 bucket. The Worker checks the webhook signature with `GITHUB_WEBHOOK_SECRET` and queues the delivery, so a restarting controller loses none. The queue consumer forwards it to `CONTROLLER_URL/webhook`, and the controller verifies the signature again. The Worker serves the dashboard pages from its own prerendered build (Workers Static Assets, nonce and CSP added per page), and proxies `/api`, `/health`, writes and WebSockets to the same controller behind Cloudflare Access, with the public Origin translated to the controller's. Agent sessions, provider logins and the journal live on the controller's host, never on the Worker.

**agent-gh** (`scripts/github-public.sh`, `scripts/github-public.ps1`): public GitHub reads as `wolfstarbot` (`WOLFSTAR_AGENT_GITHUB_LOGIN` renames it). The PowerShell build is the native Windows twin; `scripts/github-public-ps.test.ts` holds both to one read policy, so change the allowlist in both. `pnpm sync:context` and `pnpm check:context` go through `scripts/agent-context-platform.ts`, which runs the bash scripts on Linux and `scripts/sync-agent-context.ps1` on Windows. `scripts/install.sh` and `scripts/install.ps1` install it from nothing; `scripts/install.test.ts` covers both. Setup and troubleshooting: `docs/agent-gh.md`.

**ghbot** (`scripts/ghbot.sh`, `scripts/ghbot.ps1`, installed by `scripts/setup-ghbot.sh` and `scripts/setup-ghbot.ps1`): runs `gh` as `wolfstarbot` for `wolfstar-project` repositories only, with the token read from 1Password per call and never stored. It is the write twin of agent-gh. `scripts/ghbot.test.ts` runs both shells over one case table, so change the policy in both. Setup and limits: `docs/ghbot.md`.

**Worktrees**: `wt` (worktrunk) owns every worktree, at `<parent>/<repo>.<branch-slug>`. Full rules in `wolfstar-agent-kit/references/worktree-isolation.md`.

**Worktree sweep**: `scripts/worktree-sweep.sh` (systemd timer, `pnpm worktrees:service:update`) and its Windows twin `scripts/worktree-sweep.ps1` (Task Scheduler, `pnpm worktrees:task:update --root D:\codes`) remove clean worktrees whose branch is integrated, from Git and GitHub pull request state alone. Neither reads a controller label, so they run without the Service. Both scripts also delete every integrated local branch that no worktree uses, whatever its name, which T3 Code and merged pull requests leave behind, and never the default branch. The PowerShell twin adds two rules: a worktree stays while it holds an ignored file that is not regenerable (`node_modules`, `.nuxt`, `.output`) and not a byte for byte copy of the primary checkout's file. `scripts/worktree-sweep-ps.test.ts` drives it over real repositories with a Worktrunk shim. `worktree-sweep-task.ps1 update` starts in dry-run and logs to `%LOCALAPPDATA%\wolfstar-agent-kit\worktree-sweep.log`; `--apply` switches it to removing. Windows cannot read a process's working directory, so it treats a process whose command line or executable names the worktree as live.

## Adding Components

**Hook**: `hooks/[name].sh`, registered in `plugin.json`. Source `check-config.sh` for disable support. Input arrives as stdin JSON (`tool_input.*`). Deny a PreToolUse call with `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"..."}}`. Add context with `{"hookSpecificOutput":{"hookEventName":"<event>","additionalContext":"..."}}`; Claude Code ignores a top-level `additionalContext`. A failed Bash call fires PostToolUseFailure with an `error` field, not PostToolUse. Test hooks with `pnpm test:hook-output`, and check the contract at https://code.claude.com/docs/en/hooks.

**Skill**: `skills/[name]/SKILL.md` with required `name` and `description` frontmatter. Use standard Agent Skills fields and documented Claude Code settings. Omit default invocation settings. Keep SKILL.md to the decision-making core and push procedures, long bash blocks, and rubrics into `references/`. Add `templates/` for files the skill scaffolds, and only reference files that exist: dangling reference links cost a wasted turn mid-task.

**Root docs**: every repository Wolfstar owns carries the same root set and `docs/` lifecycle. The contract is `wolfstar-agent-kit/references/root-docs.md`; `pkg-conform` applies it by checklist, and nothing enforces it automatically yet.

Install locally with `/plugin install /path/to/wolfstar-agent-kit`.
