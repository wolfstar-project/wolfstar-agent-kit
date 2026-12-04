# Local HyperFrames workflow

Use [HyperFrames CLI documentation](https://hyperframes.heygen.com/packages/cli) for commands and the [composition contract](https://github.com/heygen-com/hyperframes/blob/c119acc3702a56ac1175d61bbad43b0027b1735f/skills/hyperframes/SKILL.md#contract) for timeline rules. Use those references for local rendering only. Don't run usage or telemetry commands, connect an account, enable remote previews, or use cloud rendering as part of this workflow.

## Build locally

1. Check for an existing `hyperframes` executable and `ffprobe`, and read the CLI's help. If missing, report the prerequisites and ask before installing them. Use a user-approved exact CLI version in an isolated scratch project; use pnpm for package operations and don't add dependencies to the product repository.
2. Start a blank composition with the installed CLI's `init` command, selecting `--skip-skills` if supported. Keep inputs local. Use one scene for the opening, one or more for the real action and visible result, and one for the end card. Use stable IDs and exact start and duration values. Preserve the editable HTML and assets.
3. Run `hyperframes check --json`. Fix errors and inspect representative stills, including at least one per scene. Preview the full timeline locally using `hyperframes preview`. Check opening and end card, readable UI, aspect ratio, privacy, and audio. For preview-only requests, stop here; avoid links that require hosting the project.
4. When a final file is requested, run `hyperframes render --output demo.mp4` from the composition directory. Check for a non-empty output and use `ffprobe` to verify its video stream, dimensions, and duration against the plan. Review the decoded footage at the beginning, feature result, and end, and check audio against the brief. If a render or check fails, report it and share only artifacts that exist.
