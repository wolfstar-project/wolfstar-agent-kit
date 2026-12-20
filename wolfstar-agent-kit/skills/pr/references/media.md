# Pull request media

A visible change carries its screenshots in the pull request description, in a `### 🖼️ Screenshots` section, hosted as described below. Hand-check results go in the Agent comment instead; see [verification comments](../SKILL.md#verification-comments).
[artifacts](artifacts.md) chooses which images the description carries. The rest of this file covers hosting them, and evidence media in a verification comment.

Apply the [verification comment rule](../SKILL.md#verification-comments) before sharing evidence.
Capture the actual changed surface in the real app at the pull request head. Never build UI for a capture. Keep captures of routine checks in the session.
Attach evidence only when it gives a reviewer a concrete reason to change the merge decision.
Find the existing self-identified Agent verification comment on the pull request before uploading media.
If one exists, edit that exact comment and preserve evidence that still applies.
If you cannot edit it, keep the capture in the session.

A screenshot only counts once the pull request page shows it. A file saved in a thread, a project folder, `/tmp`, or a local path in the body is not evidence: the reviewer sees a broken image or a sentence about one. Never write "screenshots are in the thread" in place of the image.

## Pick the hosting

Run this once per pull request, before capturing, and keep the answer:

```bash
gh --version
gh auth status
```

| Situation                                                                                         | Hosting                       |
| ------------------------------------------------------------------------------------------------- | ----------------------------- |
| `gh` 2.99.0 or later, signed in with `gh auth login` or a personal access token, `gh pr` allowed  | A: `gh --attach`              |
| `gh` older than 2.99.0, a GitHub App token, a sandbox that refuses `gh pr`, or A failed an upload | B: the `pr-assets` branch     |
| Neither can write to the repository                                                               | C: say so, never skip quietly |

`--attach` posts to the user-attachments store with a user token. A GitHub App installation token gets a 404 from that endpoint even with write access (cli/cli#14309), and the cloud Claude Code sessions run on one. When unsure which token you hold, try A once. A 404 or an unknown flag moves you to B without retrying.

## A: `gh --attach`

Write the body to a file with the local image paths in it, then pass each image once. `gh` rewrites the Markdown path to the uploaded asset.

```bash
WOLFSTAR_AGENT_PR_SKILL=1 gh pr create --title "TITLE" --body-file BODY.md \
  --attach ./.playwright/before.png --attach ./.playwright/after.png
```

On an existing pull request use `gh pr edit NUMBER --body-file BODY.md --attach ...` with the same pairing. In a `wolfstar-project` repository, run both with `ghbot` in place of `gh`, so the upload uses the `wolfstarbot` token. Use `--attach 'file.png#Alt text'` to set alt text. Up to 50 files, 10 MB each for images.

## B: the `pr-assets` branch

`pr-assets.sh` writes the images to a branch that never merges, through `gh api` only, so it works with an App token, an old `gh`, and in a sandbox that refuses porcelain:

```bash
bash "${CLAUDE_SKILL_DIR}/../../scripts/pr-assets.sh" upload --repo OWNER/REPO \
  --dir BRANCH-SLUG/SHORT-SHA before.png after.png
```

Resolve that path relative to the active `SKILL.md` when `CLAUDE_SKILL_DIR` is unavailable. The script needs `gh`, `jq` and `base64`.

It creates the branch the first time, refuses a path that already exists, and prints `<file><TAB><url>` for each image. The URL is `https://github.com/OWNER/REPO/blob/pr-assets/<dir>/<file>?raw=true`, which renders for everyone who can read the repository, private ones included. Without `--dir` it uses the current branch and short head SHA, so the URLs are known before the pull request exists and the description is written once.

Put those URLs in the table below. Never use a `raw.githubusercontent.com` URL: it renders only for public repositories.

The branch holds screenshots and one README, nothing else. Never open a pull request from it and never merge it. A sandbox that limits writes to one branch needs the user to allow `pr-assets` once; when it is refused, move to C.

## C: no hosting possible

Put a line in the description naming why, for example `Screenshots not attached: this session cannot write to the repository's pr-assets branch.` Keep the files, and tell the user in the reply where they are and which of the two ways would work. Do not drop the section silently and do not imply the images are visible.

## The section

Lay each pair out as a two-column table, same screen, same viewport, same state:

```markdown
### 🖼️ Screenshots

| Before                 | After                 |
| ---------------------- | --------------------- |
| ![Before](URL-OR-PATH) | ![After](URL-OR-PATH) |
```

Place it after 📚 Description and before 🧪 Testing instructions. A pull request that changes several screens gets one row per screen, with the screen named in a line above the table. Mark phone and desktop in the line above, not in the file name.

Never reuse a file name for a changed capture. GitHub caches rendered images, so a replaced file can keep showing the old picture. Name each recapture for its revision, such as `after-<short-sha>.png`; the script refuses a reused path for that reason.

After publishing, read the remote body and check that every image uses an uploaded GitHub URL and that the Screenshots section is there. If a local path remains, repair the same body with the URLs you already have. Do not upload duplicates.

## Inspect before you attach

Visually inspect every screenshot at full resolution and at its display size before it is attached. Look for clipping, overlap, overflow, alignment, contrast, missing content, and broken responsive layouts. Treat every visible defect as task scope.

If inspection finds a defect, do not upload that screenshot. Repair the UI in the task worktree. Run Step 4 and a focused browser check. Commit and push the repair without amending. Recapture the same view and inspect it again. Repeat until the attached result is clean.

Keep a labelled `Before` image only when it explains the repaired defect. Its matching `After` image must show the same area.

Take the picture before you need it. [nuxt-frontend-review](../../nuxt-frontend-review/SKILL.md) already captures the running page.

Only attach media for a visible change: a page, a component, a CLI frame, or a rendered email. Never attach a screenshot of passing tests or a green terminal.

## Video

Videos go through A only: `--attach` accepts MP4, MOV and WebM up to 10 MB on a free plan. B stores images, not video. When A is unavailable, describe the recording in the reply and keep the file.

Evidence shows a changed surface, such as a page, component, CLI frame, or rendered email.
