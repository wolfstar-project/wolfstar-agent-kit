---
name: implement-change
description: 'Use when asked to implement a feature, bug fix, or refactor in a repository, including a request that names a new setting, flag, command, hook, or helper to add.'
license: MIT
---

# Implement a change

Reuse before you add. Fit the change into the architecture before you write it.

Repository policy stays in `AGENTS.md`, `VISION.md`, and `GLOSSARY.md`. Read the ones that exist.
Before any edit, follow the [worktree isolation contract](../../references/worktree-isolation.md).

## 1. Understand

- State the intended behaviour and how you will know it works.
- Reproduce a bug before you choose a fix, when practical.
- Check what already solves it: commands, config, env vars, hooks, shared packages, dependencies.
- Verify what the existing capability does. A name or a doc line is not proof.

| Existing capability | Action                                           |
| ------------------- | ------------------------------------------------ |
| Solves it fully     | Show how to use it, and its limits. Add no code. |
| Solves part of it   | Name the gap. Extend the feature that owns it.   |
| Solves none of it   | Add the feature.                                 |

If the user asked for behaviour that nothing provides, build it. Do not swap it for a near match.

## 2. Place it

Before substantial code, trace the data flow the change touches. Then state:

- which layer owns the behaviour, and which abstraction it extends;
- every twin that must change with it: other platform, other Agent provider, manifest, generated copy, docs;
- the tradeoff, when the change adds a second source of truth or a special case.

Keep refactoring bounded to the change.

**Bug fix:** run `git log --since='6 weeks ago' -- <file>`. If an earlier fix restored the same
property, fix the cause, or say in the PR why this is another case of it.

## 3. Reuse

- Search for similar logic, helpers, and tests. Read the callers of a candidate helper.
- If the logic exists but is not reusable, extract it and update its callers.
- Apply the same check to the code you just wrote.
- Keep code apart when the contracts differ, even if it looks alike.

## 4. Implement and verify

1. Write the smallest cohesive change. Use the `ts-design-patterns` skill for state, errors, and boundaries.
2. Test observable behaviour with the `unit-tests` skill.
3. Update docs that the repository policy requires.
4. Run `check`. Investigate every failure.
5. Review the whole diff with the `review-findings` skill. Fix what you verify, then run `check` again.
6. Commit, push, or open a PR only with authorization. Use the `pr` skill.

## Report

Scale to the change:

- what changed;
- existing capabilities considered, and the reuse or extraction chosen;
- architecture effects that matter;
- what you did not verify.
