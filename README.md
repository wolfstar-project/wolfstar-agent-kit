<p align="center">
  <a href="https://github.com/wolfstar-project/wolfstar-agent-kit">
    <img src=".github/banner.png" alt="wolfstar-agent-kit banner" width="100%">
  </a>
</p>

<h1>wolfstar-agent-kit</h1>

> 🤖 Wolfstar Project's agent kit for Nuxt and TypeScript work. 40 Skills, 8 hooks, and a service that works on [GitHub](https://github.com) repositories autonomously.

It installs as a [Claude Code](https://claude.com/code) plugin. Codex reads the
same directory and picks up the Skills.

Maintained by [Wolfstar Project](https://github.com/wolfstar-project). Contact: [contact@wolfstar.rocks](mailto:contact@wolfstar.rocks).

> [!IMPORTANT]
> These are Wolfstar Project's defaults, not general advice. Fork the project and adapt them to your needs.

## Features

- 🎨 **Nuxt frontends**: Build on Nuxt UI v4+, then review the result by running it, not by reading it
- 🧠 **Architecture review**: Separate rubrics for a Nuxt app and a plain TypeScript package
- 📦 **Package conformance**: One pass over workspace catalogs, [Oxlint](https://oxc.rs/docs/guide/usage/linter.html), [Oxfmt](https://oxc.rs/docs/guide/usage/formatter.html), [Vitest](https://vitest.dev), CI, and playgrounds
- ✍️ **Writing**: PRs, changelogs, tweets. Plus a pass that strips the AI tells back out
- 📋 **Triage**: Issues, open pull requests, [Sentry](https://sentry.io), and the inbox
- 🪝 **Hooks**: [pnpm](https://pnpm.io) only. Lint on save. Checks before every push
- 🤖 **GitHub agent**: A local service that reads and validates issues, implements fixes, and reviews PRs while I do something else

## How I use it

My main checkout stays clean, I never work in it. Every task gets its own worktree with [worktrunk](https://github.com/max-sixty/worktrunk). The agent works in there and it can't push until [`check`](./bin/check) passes lint and typecheck, through a git [`pre-push` hook](./agent-context/git-hooks/pre-push). CI runs the tests. Then the [`pr` Skill](./wolfstar-agent-kit/skills/pr/SKILL.md) opens the pull request. The [hooks](./wolfstar-agent-kit/hooks) block the command if any of that gets skipped, which is good, because I skip things when I'm tired.

The other part runs on its own. [The service](./packages/wolfstar-github-agent/README.md) checks configured repositories for issues and pull requests that have been waiting. It reads each issue and validates it against the code before deciding whether it is ready to implement or needs more information or a spec. Once ready, and approved when required, the agent implements the fix, verifies it, and opens a pull request. Pull requests go through a [read-only review](./wolfstar-agent-kit/skills/adversarial-review/SKILL.md). If the reviewer finds something real, a second agent does the fix, then the whole thing gets reviewed again.

The bit I still have to do is read all of it. That's the slow part, not the agents. So I make them show me something first: a test that was failing and now passes, a typecheck, or for frontend work [the page running in a browser](./wolfstar-agent-kit/skills/nuxt-frontend-review/SKILL.md). [Small stuff like dependency bumps](./wolfstar-agent-kit/references/auto-merge.md) merges without me. If there's a real decision in it, it waits.

## Get Started

### Claude Code

```bash
/plugin marketplace add wolfstar-project/wolfstar-agent-kit
/plugin install wolfstar-agent-kit
```

Install a local checkout instead when you are changing the plugin:

```bash
/plugin install /path/to/wolfstar-agent-kit
```

### Codex

Codex installs the nested plugin directory, [`wolfstar-agent-kit/`](./wolfstar-agent-kit), from this checkout's marketplace.

```bash
codex plugin marketplace add "$PWD"
codex plugin add wolfstar-agent-kit@wolfstar-agent-kit
```

The plugin carries the Skills. Codex copies it into its cache, and `pnpm sync:context` refreshes that copy.
The guards run as user hooks from `~/.codex/hooks.json`, which `pnpm sync:context` writes. Trust them once in `/hooks`, or in **Settings > Hooks** in the desktop app.
Codex trusts a plugin hook against the whole plugin, so a plugin hook would need review after every kit change. A user hook keeps its trust until its definition changes.

## Skills

Personal Skills live in [`wolfstar-agent-kit/skills/`](./wolfstar-agent-kit/skills).
`pr-evidence`, `review-findings`, `review-replies`, and the merge cleanup in `take-ownership` adapt Aref Mozafari's MIT-licensed [pr-evidence](https://github.com/ArefMozafari/pr-evidence), [review-findings](https://github.com/ArefMozafari/review-findings), [review-replies](https://github.com/ArefMozafari/review-replies), and [post-merge-cleanup](https://github.com/ArefMozafari/post-merge-cleanup).
Portable Skills come from [Brundlefly](https://github.com/harlan-zw/brundlefly) and [Ripast](https://github.com/wolfstar-project/ripast).
The [Ripast skill](https://github.com/wolfstar-project/ripast/blob/main/packages/cli/skills/ripast/SKILL.md) lives in Ripast's repository.
The declaration pins its source commit.
Run `pnpm sync:skills` to install the declared Skills through skilld.
Use a skilld CLI that supports `skilld sync`.
Brundlefly delivery uses verified skilld artifacts from its public repository.
The command preserves unrelated installed Skills and refuses name conflicts.
It adopts existing links only when their files match the pinned source.
Run `pnpm check:skills` to check installed content, targets, and required Skills.
Skills reach Codex, Claude Code, and OpenCode through the same declaration.
The dedicated store lives at `~/.local/share/wolfstar-agent-kit/skilld`.
The existing skilld store keeps its files.
Service updates run the same restore before starting workers on either host.

| Brundlefly Skill       | Use                                                                                                          |
| ---------------------- | ------------------------------------------------------------------------------------------------------------ |
| `im-part-human`        | Edit prose while preserving facts and voice. Replaces `im-not-a-fly`, `write-human`, and `humanize-writing`. |
| `technical-guide`      | Research and verify individual technical articles.                                                           |
| `release-notes`        | Write release notes that help readers decide whether to upgrade and understand required changes.             |
| `im-not-a-human`       | Compress agent text while preserving its meaning. Replaces `im-a-fly` and `agentify-text`.                   |
| `pull-request-summary` | Check a pull request description before `pr` posts it.                                                       |
| `glossary`             | Create or audit GLOSSARY.md for names and vocabulary drift.                                                  |
| `copywriting`          | Create or audit COPY.md for voice and canonical wording.                                                     |

[`skilld.json`](./.skills/skilld.json) declares exact sources, Agent targets, and required Skills.
The `pr` Skill uses Brundlefly's `pull-request-summary` to check the description. The `pr` Skill handles opening and updating the pull request.
`content-refresh` coordinates collections and uses `technical-guide` for each technical article.
Brundlefly's [`release-notes`](https://skilld.dev/gh/harlan-zw/brundlefly/release-notes) owns release text and its evidence.
The declaration installs it alongside the other portable writing Skills.
The personal kit does not bundle this Skill in its marketplace package. Run `pnpm sync:skills` from this checkout.

| Skill                                                                                                           | Description                                                                                                    |
| --------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| [`adversarial-review`](./wolfstar-agent-kit/skills/adversarial-review/SKILL.md)                                 | Review a pull request, send findings to Repair, and report the result on GitHub                                |
| [`agent-feedback`](./wolfstar-agent-kit/skills/agent-feedback/SKILL.md)                                         | Improve one Agent Skill from explicit Review feedback                                                          |
| [`browser`](./wolfstar-agent-kit/skills/browser/SKILL.md)                                                       | Select Chrome identities, use prompt-free debugging, and clean up task tabs                                    |
| [`content-refresh`](./wolfstar-agent-kit/skills/content-refresh/SKILL.md)                                       | Refresh articles through verified sources, reviewed briefs, screenshots, and publication checks                |
| [`demo-video`](./wolfstar-agent-kit/skills/demo-video/SKILL.md)                                                 | Capture real product demos and render short launch videos with HyperFrames                                     |
| [`email-triage`](./wolfstar-agent-kit/skills/email-triage/SKILL.md)                                             | Review inbox email with [Himalaya](https://github.com/pimalaya/himalaya) and propose actions                   |
| [`email-usage`](./wolfstar-agent-kit/skills/email-usage/SKILL.md)                                               | Choose email addresses, Himalaya accounts, and mail permissions                                                |
| [`lab`](./wolfstar-agent-kit/skills/lab/SKILL.md)                                                               | Build multi-variant mockups of pages, components, or brand directions inside the real Nuxt app                 |
| [`overserve`](./wolfstar-agent-kit/skills/overserve/SKILL.md)                                                   | Run active-user over-serve sweeps and value audits for a product                                               |
| [`wolfstar-github-agent`](./wolfstar-agent-kit/skills/wolfstar-github-agent/SKILL.md)                           | Drive or diagnose the local GitHub service                                                                     |
| [`i-dont-know-just-keep-working`](./wolfstar-agent-kit/skills/i-dont-know-just-keep-working/SKILL.md)           | Find related gaps, bugs, and improvements, then rank next steps by impact, effort, and confidence              |
| [`implement-change`](./wolfstar-agent-kit/skills/implement-change/SKILL.md)                                     | Implement a change: reuse what exists, place it in the architecture, verify it                                 |
| [`improve-ts-pkg-architecture`](./wolfstar-agent-kit/skills/improve-ts-pkg-architecture/SKILL.md)               | Find architecture improvements in a TypeScript package                                                         |
| [`issue-triage`](./wolfstar-agent-kit/skills/issue-triage/SKILL.md)                                             | Rank open issues by impact and difficulty                                                                      |
| [`nuxt-frontend-design`](./wolfstar-agent-kit/skills/nuxt-frontend-design/SKILL.md)                             | Build and polish Nuxt UI v4+ pages and design systems                                                          |
| [`nuxt-frontend-review`](./wolfstar-agent-kit/skills/nuxt-frontend-review/SKILL.md)                             | Run a Nuxt frontend and check it against its contract                                                          |
| [`nuxt-improve-codebase-architecture`](./wolfstar-agent-kit/skills/nuxt-improve-codebase-architecture/SKILL.md) | Find Nuxt-native architecture improvements                                                                     |
| [`nuxt-4-minors-migration`](./wolfstar-agent-kit/skills/nuxt-4-minors-migration/SKILL.md)                       | Move a Nuxt 4 site to the latest 4.x release with compatibility version 5, and migrate what the minors changed |
| [`pkg-conform`](./wolfstar-agent-kit/skills/pkg-conform/SKILL.md)                                               | Conform or scaffold a TypeScript package or Nuxt module                                                        |
| [`plan-ceo`](./wolfstar-agent-kit/skills/plan-ceo/SKILL.md)                                                     | Challenge scope and strategy before anyone writes code                                                         |
| [`pr`](./wolfstar-agent-kit/skills/pr/SKILL.md)                                                                 | Create or update a pull request from current work                                                              |
| [`pr-evidence`](./wolfstar-agent-kit/skills/pr-evidence/SKILL.md)                                               | Loaded by `pr` on every PR: screenshots or a focused snippet, and the Testing instructions section             |
| [`pr-lens`](./wolfstar-agent-kit/skills/pr-lens/SKILL.md)                                                       | Draw a change as animated architecture and data-flow diagrams with [PR Lens](https://prlens.dev)               |
| [`pr-triage`](./wolfstar-agent-kit/skills/pr-triage/SKILL.md)                                                   | Review, fix, and prioritize open pull requests in your repositories                                            |
| [`close-off`](./wolfstar-agent-kit/skills/close-off/SKILL.md)                                                   | Finish loose ends, verify delivery, clean task-owned Git state                                                 |
| [`wolfstar-announcements`](./wolfstar-agent-kit/skills/wolfstar-announcements/SKILL.md)                         | Write release, stage, and hotfix announcements for Discord and the website                                     |
| [`wolfstar-brand-guidelines`](./wolfstar-agent-kit/skills/wolfstar-brand-guidelines/SKILL.md)                   | Apply the WolfStar logo, colors, type, and voice to product UI and promo graphics                              |
| [`daily-checkin`](./wolfstar-agent-kit/skills/daily-checkin/SKILL.md)                                           | Run nuxt-checkin and interpret site prompt items                                                               |
| [`dependency-updates`](./wolfstar-agent-kit/skills/dependency-updates/SKILL.md)                                 | Attempt weekly dependency updates, including majors, in one pull request                                       |
| [`ci-review`](./wolfstar-agent-kit/skills/ci-review/SKILL.md)                                                   | Review CI warnings and errors, then propose verified repairs                                                   |
| [`review-findings`](./wolfstar-agent-kit/skills/review-findings/SKILL.md)                                       | Review a diff inline and report findings with comments ready to paste                                          |
| [`review-replies`](./wolfstar-agent-kit/skills/review-replies/SKILL.md)                                         | Answer human review threads on your own PR one at a time                                                       |
| [`seo-review`](./wolfstar-agent-kit/skills/seo-review/SKILL.md)                                                 | Triage a Site's NuxtSEO actions and repair the ones the code owns                                              |
| [`vitals-review`](./wolfstar-agent-kit/skills/vitals-review/SKILL.md)                                           | File a Site's poor field vitals and persistent lab drops from NuxtSEO, then repair them                        |
| [`sentry-checkin`](./wolfstar-agent-kit/skills/sentry-checkin/SKILL.md)                                         | Triage open Sentry issues and repair them with verified PRs                                                    |
| [`take-ownership`](./wolfstar-agent-kit/skills/take-ownership/SKILL.md)                                         | Finish delivery, reconcile loose ends, and clean task-owned Git state                                          |
| [`ts-design-patterns`](./wolfstar-agent-kit/skills/ts-design-patterns/SKILL.md)                                 | Apply the Effect-inspired TypeScript design principles                                                         |
| [`tweet`](./wolfstar-agent-kit/skills/tweet/SKILL.md)                                                           | Find tweet ideas, plan launch posts, and draft tweets with visuals                                             |
| [`unit-tests`](./wolfstar-agent-kit/skills/unit-tests/SKILL.md)                                                 | Write or review unit tests through exported behavior                                                           |

## Hooks

Claude Code reads the hooks from [`.claude-plugin/plugin.json`](./wolfstar-agent-kit/.claude-plugin/plugin.json).
That manifest is the only place a hook is registered. The install script, the drift
check, and the opencode plugin all derive their lists from it.
Codex reads `~/.codex/hooks.json`, which `pnpm sync:context` renders from
[`hooks/codex.json`](./wolfstar-agent-kit/hooks/codex.json).
`pnpm test:codex-hooks` fails when its Bash guards differ from the Claude manifest.

| Event                     | Hook                                                                          | Description                                                                           |
| ------------------------- | ----------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| SessionStart              | [`session-start.sh`](./wolfstar-agent-kit/hooks/session-start.sh)             | Detect the project type, print the Git state                                          |
| PreToolUse (Bash)         | [`pnpm-only.sh`](./wolfstar-agent-kit/hooks/pnpm-only.sh)                     | Block [npm](https://npmjs.com), yarn, and npx                                         |
| PreToolUse (Bash)         | [`wt-only.sh`](./wolfstar-agent-kit/hooks/wt-only.sh)                         | Keep every worktree owned by `wt`                                                     |
| WorktreeCreate            | [`wt-worktree-create.sh`](./wolfstar-agent-kit/hooks/wt-worktree-create.sh)   | Create Claude Code worktrees with `wt`, from the caller's HEAD                        |
| WorktreeRemove            | [`wt-worktree-remove.sh`](./wolfstar-agent-kit/hooks/wt-worktree-remove.sh)   | Remove them with `wt`, never with force                                               |
| PreToolUse (Bash)         | [`himalaya-read-only.sh`](./wolfstar-agent-kit/hooks/himalaya-read-only.sh)   | Keep every agent's email access read only                                             |
| PreToolUse (Bash)         | [`pr-skill-only.sh`](./wolfstar-agent-kit/hooks/pr-skill-only.sh)             | Require the `pr` Skill to open a pull request or edit its description                 |
| PreToolUse (Bash)         | [`cf-d1-routing.sh`](./wolfstar-agent-kit/hooks/cf-d1-routing.sh)             | Send remote D1 queries to `cf`, which keeps its login when the wrangler login expires |
| PreToolUse (Bash)         | [`merged-branch-guard.sh`](./wolfstar-agent-kit/hooks/merged-branch-guard.sh) | Block commits on an already merged branch                                             |
| PreToolUse (Bash)         | [`pre-commit-push.sh`](./wolfstar-agent-kit/hooks/pre-commit-push.sh)         | Add the commit format before a commit                                                 |
| PostToolUse (Write, Edit) | [`oxlint.sh`](./wolfstar-agent-kit/hooks/oxlint.sh)                           | Autofix lint and format the file that changed                                         |
| PostToolUse (Bash)        | [`command-not-found.sh`](./wolfstar-agent-kit/hooks/command-not-found.sh)     | Recover from a missing shell command                                                  |

Two more scripts run outside the hook events:
[`check.sh`](./wolfstar-agent-kit/hooks/check.sh) runs the configured project
checks, and [`check-config.sh`](./wolfstar-agent-kit/hooks/check-config.sh) reads
the per-project config the others source.

### Windows

Every hook has a PowerShell 7 twin beside it, a `.ps1` with the same name.
[`plugin.windows.json`](./wolfstar-agent-kit/.claude-plugin/plugin.windows.json)
registers them in the same order. A test runs each pair over one command list and
fails when the answers differ.

In PowerShell 7, run `pnpm sync:context`. It copies the hooks and that manifest to
`~/.local/share/wolfstar-agent-kit`, and the opencode plugin to
`~/.config/opencode/plugins`. opencode then runs the `.ps1` hooks in `pwsh`.
For Claude Code, install the directory as a plugin:

```powershell
/plugin install $HOME/.local/share/wolfstar-agent-kit
```

Codex has no Windows hooks yet. A hook change is two edits, the `.sh` and the `.ps1`.

Turn a hook off for one project with `.claude/hooks.json`:

```json
{
  "disabled": ["oxlint", "oxfmt", "pre-commit-push"]
}
```

## GitHub Agent

[`packages/wolfstar-github-agent`](./packages/wolfstar-github-agent/README.md) is a
local service. It watches my repositories, runs Agents on the issues and pull
requests it finds, and shows the result on a dashboard. Reviews are read only,
and every material finding goes to a fresh Repair Agent, so nothing merges on
the reviewer's own word.

```bash
pnpm service:status    # Show the service state
pnpm service:update    # Rebuild and restart
```

## Reference

The Skills defer to these when the rules get long:

- [Worktree isolation](./wolfstar-agent-kit/references/worktree-isolation.md), how `wt` owns every worktree
- [Auto-merge](./wolfstar-agent-kit/references/auto-merge.md), what the agent may merge without me
- [Code comments](./wolfstar-agent-kit/references/code-comments.md), when a comment earns its line

[Public GitHub reads](./docs/agent-gh.md) covers `agent-gh` on Linux and in Windows PowerShell 7.

Design notes for the service live in [`docs/plans/`](./docs/plans).

## Development

No build step for the plugin itself: [bash hooks](./wolfstar-agent-kit/hooks) plus
[markdown Skills](./wolfstar-agent-kit/skills). The service in `packages/` does
build.

```bash
pnpm install
check                 # Parallel lint, typecheck, and test
pnpm lint:fix         # Oxlint autofix + Oxfmt
pnpm check:context    # Check the shared agent context for drift
pnpm release patch    # From a release branch: bump the version, open a pull request
```

## License

Licensed under the [MIT license](./LICENSE.md).
