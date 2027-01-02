// The git pre-push hook runs `check` without tests, driven here through real pushes.
// A stub `check` on PATH records each call.
import { execFileSync, spawnSync } from 'node:child_process'
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { delimiter, join, resolve } from 'node:path'
import { afterEach, describe, expect, it } from 'vitest'

const hooks = resolve('agent-context/git-hooks')

const roots: string[] = []
afterEach(() => roots.splice(0).forEach((root) => rmSync(root, { recursive: true, force: true })))

/** A HOME with one repository under `directory`, a bare remote, and a stub `check`. */
function fixture(directory = 'codes/example', status = 0) {
  const home = realpathSync(mkdtempSync(join(tmpdir(), 'pre-push-')))
  roots.push(home)
  const bin = join(home, 'bin')
  const repository = join(home, directory)
  const log = join(home, 'calls')
  mkdirSync(bin)
  mkdirSync(repository, { recursive: true })
  writeFileSync(
    join(bin, 'check'),
    `#!/bin/sh\necho "$PWD|$CHECK_SKIP|\${GIT_DIR:-unset}" >> '${log}'\nexit ${status}\n`,
  )
  chmodSync(join(bin, 'check'), 0o755)
  const env = {
    ...process.env,
    HOME: home,
    PATH: `${bin}${delimiter}${process.env.PATH}`,
    GIT_CONFIG_GLOBAL: '/dev/null',
    GIT_CONFIG_SYSTEM: '/dev/null',
  }
  const git = (cwd: string, ...args: string[]) =>
    execFileSync('git', ['-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', '-C', cwd, ...args], {
      env,
      encoding: 'utf8',
      stdio: 'pipe',
    })
  git(home, 'init', '--quiet', '--bare', '--initial-branch=main', 'origin.git')
  git(repository, 'init', '--quiet', '--initial-branch=main')
  git(repository, 'remote', 'add', 'origin', join(home, 'origin.git'))
  git(repository, 'commit', '--quiet', '--allow-empty', '-m', 'chore: base')
  git(repository, 'config', 'core.hooksPath', hooks)
  const push = (cwd: string, ...args: string[]) =>
    spawnSync('git', ['-C', cwd, 'push', '--quiet', 'origin', ...args], { env, encoding: 'utf8' })
  const calls = () => {
    try {
      return readFileSync(log, 'utf8').trim().split('\n')
    } catch {
      return [] // No log means `check` never ran.
    }
  }
  const disable = (config: string) => {
    mkdirSync(join(repository, '.claude'))
    writeFileSync(join(repository, '.claude', 'hooks.json'), config)
  }
  return { home, repository, git, push, calls, disable }
}

describe.skipIf(process.platform === 'win32')('git pre-push hook', () => {
  it.each(['pkg/a', 'sites/a', 'codes/a', 'orca/workspaces/a/b'])(
    'refuses a push under ~/%s when check fails',
    (directory) => {
      const { repository, push, calls } = fixture(directory, 1)
      const result = push(repository, 'main')
      expect(result.status).not.toBe(0)
      expect(result.stderr).toContain('Push refused')
      expect(calls()).toEqual([`${repository}|test,|unset`])
    },
  )

  it('allows a push when check passes', () => {
    const { repository, push, calls } = fixture()
    expect(push(repository, 'main').status).toBe(0)
    expect(calls()).toHaveLength(1)
  })

  it('checks the worktree being pushed, without the GIT_DIR git exports', () => {
    const { home, repository, git, push, calls } = fixture()
    const worktree = join(home, 'codes', 'other tree')
    git(repository, 'worktree', 'add', '--quiet', '-b', 'topic', worktree)
    expect(push(worktree, 'topic').status).toBe(0)
    expect(calls()).toEqual([`${worktree}|test,|unset`])
  })

  it('runs nothing outside the trusted roots', () => {
    const { repository, push, calls } = fixture('downloads/a', 1)
    expect(push(repository, 'main').status).toBe(0)
    expect(calls()).toEqual([])
  })

  it('runs nothing for a branch deletion', () => {
    const { repository, git, push, calls } = fixture('codes/a', 1)
    git(repository, 'push', '--quiet', '--no-verify', 'origin', 'main:gone')
    expect(push(repository, '--delete', 'gone').status).toBe(0)
    expect(calls()).toEqual([])
  })

  it('passes the disabled tools to check', () => {
    const { repository, push, calls, disable } = fixture()
    disable('{"disabled":["oxlint","typecheck"]}')
    push(repository, 'main')
    expect(calls()).toEqual([`${repository}|test,oxlint,typecheck,|unset`])
  })

  it('runs nothing when the repository disables the hook', () => {
    const { repository, push, calls, disable } = fixture('codes/a', 1)
    disable('{"disabled":["pre-push"]}')
    expect(push(repository, 'main').status).toBe(0)
    expect(calls()).toEqual([])
  })
})
