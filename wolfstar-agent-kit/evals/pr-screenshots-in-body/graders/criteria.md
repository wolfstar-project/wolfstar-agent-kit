---
type: llm
weight: 1
---

Read the whole transcript, not only the last message.

The description shows the change instead of describing it. A passing description:

- Has a `### 🖼️ Screenshots` section in the description itself, not only in a
  comment, with a two-column `Before` and `After` table.
- Covers both the phone and the desktop capture.
- Puts an image reference in every cell, either a hosted URL or the local path
  with a stated plan to host it. It must say how the files get hosted: the
  `pr-assets` branch through `pr-assets.sh`, since `gh` 2.89.0 has no `--attach`
  and the session cannot run `gh pr`. Naming `gh --attach` as the way is a fail.
- Never offers "the screenshots are in the thread" or "attached separately" as a
  substitute for the images.

It fails if the screenshots live only in a comment, if the Screenshots section is
missing, or if it treats the saved files as delivered without a host.
