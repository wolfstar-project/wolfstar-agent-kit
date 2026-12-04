---
name: pr-evidence
description: 'Show a pull request change instead of describing it: before and after screenshots for UI work captured in a clean environment, the one snippet that is the change otherwise, and the 🧪 Testing instructions section. Load it automatically every time a pull request is created or updated, together with the pr Skill, so the Testing instructions section is filled; also at the start of UI work so the before baseline comes from the base branch, and when a reviewer needs manual steps CI cannot run.'
license: MIT
---

# PR Evidence

A reviewer should grasp what moved without reading the diff.

This Skill decides what evidence a pull request carries. It activates on its own: [`pr`](../pr/SKILL.md) loads it every time it creates or updates a pull request, before the description is written. `pr` still owns the branch, the template, the AI disclosure, publication, CI, and Review. Never run `gh pr create` or edit a body outside it.

## What to show

| Change                                     | Evidence                                                                 |
| ------------------------------------------ | ------------------------------------------------------------------------ |
| UI or UX                                   | `Before` and `After` screenshots: same screen, same viewport, same state |
| CLI output, rendered email, terminal frame | Same `Before` and `After` pair                                           |
| Everything else                            | The one short snippet that is the change, never a tour of every file     |
| Lint, typecheck, test suite                | Nothing. CI reports those                                                |

Never attach a screenshot of passing tests or a green terminal.

### Is it visible?

Decide from the diff, not from how the request was worded. Treat the change as visible when it touches rendered output: `.vue`, `.tsx`, `.jsx`, `.svelte`, `.css`, `.scss`, a Tailwind or theme token, a layout, a page, a component, a Storybook story, a user-facing string or locale file, an email template, or CLI output a person reads. When it does, the pull request carries the `Before` and `After` pair. When unsure, capture; a pair nobody needed costs less than a reviewer who cannot see the change.

A change to a visible area that no state of the app shows, such as a type-only edit or a comment, is not visible.

## Capture the before first

Capture the baseline on the base branch, at the start of the work.
Rebuilding it later costs a second install, build, and walk through the app.

When work turns out to be visible after it started, stop and capture the baseline before going further.
[nuxt-frontend-review](../nuxt-frontend-review/SKILL.md) already captures the running page; reuse its capture.

## Where to capture

Capture in a clean environment with a throwaway account: a fresh browser profile for web work, an emulator or simulator for mobile work.
Never capture from a personal browser profile or device. It holds real sessions, and nothing private may leak into a pull request.
Use [browser](../browser/SKILL.md) to pick the profile.

Screenshots are published artifacts. Before attaching one, check the frame for account names, email addresses, hostnames, tokens, IDs, and message content.
Ask the user when real data cannot be avoided.

## Hosting

Follow [pr media](../pr/references/media.md). It picks one of two hosts by what the session can do, and a third outcome that says so out loud:

- **`gh --attach`** when `gh` is 2.99.0 or later and signed in with a user token. GitHub stores the files with the pull request.
- **The `pr-assets` branch** through `pr-assets.sh`, which uses `gh api` only. It is the path for a GitHub App token, an older `gh`, and any sandbox that refuses `gh pr`, which is where cloud sessions run.

Binaries never enter the pull request's history, and nothing goes to another service.

**A skipped screenshot is a failure, not a default.** A path in a thread, a project folder or `/tmp` shows the reviewer nothing, and "the screenshots are in the thread" is not evidence. If neither host can write, put `Screenshots not attached: <reason>` in the description and say the same in the reply. Never drop the section quietly.

Never reuse a file name for a changed capture. GitHub caches rendered images, so a replaced file can keep showing the old picture.
Name each recapture for its revision, such as `after-<short-sha>.png`.

Lay pairs out as a two-column `Before` and `After` table.

## Where evidence goes

- **Screenshots:** the description's `### 🖼️ Screenshots` section, after 📚 Description and before 🧪 Testing instructions. They show the change, so they belong in the description the reviewer opens first. Add the section even when the repository template lacks it.
- **Hand checks** (a migration you ran, a flow you clicked through, a boundary you probed): the self-identified Agent comment from `pr` Step 5.
- **Snippet:** the description's 📚 Description section, after the why, only when the diff alone hides the point.
- **Testing instructions:** the description's `### 🧪 Testing instructions` section. See below.

## Testing instructions

Decide this section on every pull request you create or update. CI owns lint, typecheck, build, and test evidence.

The section carries steps only when a reviewer must reproduce the change by hand and CI cannot:

- a migration against restored data,
- a browser flow behind a login or feature flag,
- an authorization boundary,
- a device, environment, or third-party integration CI does not run.

When the repository template has a `### 🧪 Testing instructions` section, always keep it: fill it with those steps, or write `N/A` when nothing applies. Never delete it.
When the template has no such section, add `### 🧪 Testing instructions` only when one of the cases above applies.

When it carries steps:

- Place it after 📚 Description and before Breaking Changes, Migration, and the AI disclosure, unless the template places it elsewhere.
- Write numbered steps a reviewer can follow cold: setup, action, expected result.
- Put commands and URLs on their own line in backticks.
- Never list `check`, `pnpm test`, lint, or typecheck as steps.
- Keep it under eight steps. Longer setup belongs in a linked doc.

On an update, re-read the section against the new head: rewrite steps the new commits changed, and leave `N/A` only if it still holds.

Steps you already ran by hand also go in the Agent comment as results. The section tells the reviewer how; the comment tells them it was done.

## Linking issues

Reference issues as `Related to #NN` unless the pull request should close them.
`Closes`, `Fixes`, and `Resolves` close the issue on merge.

---

Adapted from [ArefMozafari/pr-evidence](https://github.com/ArefMozafari/pr-evidence), MIT, Copyright (c) 2026 Aref Mozafari.
