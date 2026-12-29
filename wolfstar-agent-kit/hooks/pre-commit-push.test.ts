// pre-commit-push runs `check` without tests before a commit, push, or pull request, and denies on failure.
// A stub `check` on PATH keeps each case hermetic. Both twins run when pwsh is present.
import { spawnSync } from 'node:child_process'
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { delimiter, dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { afterEach, describe, expect, it } from 'vitest'

const hooks = dirname(fileURLToPath(import.meta.url))
const pwsh = process.env.WOLFSTAR_PWSH ?? 'pwsh'
const available = spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', '1']).status === 0
if (!available && process.env.CI) throw new Error(`PowerShell 7 is required in CI: ${pwsh}`)
const hasBash = process.platform !== 'win32' && spawnSync('jq', ['--version']).status === 0

const roots: string[] = []
afterEach(() => roots.splice(0).forEach((root) => rmSync(root, { recursive: true, force: true })))
const temporary = () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'commit-gate-')))
  roots.push(root)
  return root
}

/** A `check` that records where and how it ran, then exits with `status`. */
function stubCheck(status: number) {
  const bin = temporary()
  const log = join(bin, 'calls')
  const script = join(bin, 'check')
  writeFileSync(script, `#!/bin/sh\necho "$PWD|$CHECK_SKIP" >> '${log}'\necho 'typecheck FAILED'\nexit ${status}\n`)
  chmodSync(script, 0o755)
  const calls = () => {
    try {
      return readFileSync(log, 'utf8').trim().split('\n')
    } catch {
      return [] // No log means `check` never ran.
    }
  }
  return { bin, calls }
}

const shells = [
  { shell: 'bash', skip: !hasBash, command: 'bash', args: [join(hooks, 'pre-commit-push.sh')] },
  {
    shell: 'pwsh',
    skip: !available || !hasBash,
    command: pwsh,
    args: ['-NoProfile', '-NonInteractive', '-File', join(hooks, 'pre-commit-push.ps1')],
  },
]

describe.each(shells)('pre-commit-push ($shell)', { timeout: 120_000 }, ({ skip, command, args }) => {
  function hook(toolCommand: string, cwd: string, bin: string) {
    const result = spawnSync(command, args, {
      cwd,
      input: JSON.stringify({ cwd, tool_input: { command: toolCommand } }),
      encoding: 'utf8',
      env: {
        ...process.env,
        PATH: `${bin}${delimiter}${process.env.PATH}`,
        XDG_STATE_HOME: temporary(),
        XDG_CACHE_HOME: temporary(),
      },
    })
    expect(result.status).toBe(0)
    const text = result.stdout.trim()
    return text ? JSON.parse(text).hookSpecificOutput : null
  }

  it
    .skipIf(skip)
    .each(['git commit -m x', 'git push', 'gh pr create --fill', 'ghbot pr create --fill', 'FOO=1 git push'])(
    'denies `%s` when check fails',
    (toolCommand) => {
      const check = stubCheck(1)
      const output = hook(toolCommand, temporary(), check.bin)
      expect(output.permissionDecision).toBe('deny')
      expect(output.permissionDecisionReason).toContain('typecheck FAILED')
    },
  )

  it.skipIf(skip).each(['git status', 'echo git push', 'echo "git commit -m x"', ''])(
    'runs no check for `%s`',
    (toolCommand) => {
      const check = stubCheck(1)
      expect(hook(toolCommand, temporary(), check.bin)).toBeNull()
      expect(check.calls()).toEqual([])
    },
  )

  it.skipIf(skip)('keeps the commit format context when check passes', () => {
    const output = hook('git commit -m x', temporary(), stubCheck(0).bin)
    expect(output.permissionDecision).toBeUndefined()
    expect(output.additionalContext).toContain('Commit format')
  })

  it.skipIf(skip).each(['cd sub && git push', 'git -C sub push'])(
    'checks the directory `%s` targets',
    (toolCommand) => {
      const root = temporary()
      mkdirSync(join(root, 'sub'))
      const check = stubCheck(0)
      hook(toolCommand, root, check.bin)
      expect(check.calls()).toEqual([`${join(root, 'sub')}|test,`])
    },
  )

  it.skipIf(skip)('skips tests and the disabled tools', () => {
    const root = temporary()
    mkdirSync(join(root, '.claude'))
    writeFileSync(join(root, '.claude', 'hooks.json'), '{"disabled":["oxlint"]}')
    const check = stubCheck(0)
    hook('git push', root, check.bin)
    expect(check.calls()).toEqual([`${root}|oxlint,test,`])
  })

  it.skipIf(skip)('runs nothing when the project disables the hook', () => {
    const root = temporary()
    mkdirSync(join(root, '.claude'))
    writeFileSync(join(root, '.claude', 'hooks.json'), '{"disabled":["pre-commit-push"]}')
    const check = stubCheck(1)
    expect(hook('git push', root, check.bin)).toBeNull()
    expect(check.calls()).toEqual([])
  })
})
