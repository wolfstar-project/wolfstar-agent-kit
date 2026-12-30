import { execFileSync, spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { delimiter, join, resolve } from 'node:path'
import process from 'node:process'
import { afterEach, expect, it, vi } from 'vitest'

// Git subprocesses need the same timeout as the Service integration tests.
vi.setConfig({ testTimeout: 30_000 })

const script = resolve('scripts/release.ts')
const fixtures: string[] = []

function fixture() {
  const cwd = mkdtempSync(join(tmpdir(), 'release-preview-'))
  fixtures.push(cwd)
  const git = (...args: string[]) =>
    execFileSync('git', ['-c', 'core.hooksPath=/dev/null', ...args], { cwd, encoding: 'utf8' }).trim()
  git('init', '--quiet')
  git('config', 'user.name', 'Release test')
  git('config', 'user.email', 'release@example.com')
  // A global tag.gpgsign or commit.gpgsign must not reach the fixture.
  git('config', 'tag.gpgsign', 'false')
  git('config', 'commit.gpgsign', 'false')
  for (const dir of ['wolfstar-agent-kit/.claude-plugin', 'wolfstar-agent-kit/.codex-plugin', '.claude-plugin'])
    mkdirSync(join(cwd, dir), { recursive: true })
  mkdirSync(join(cwd, 'wolfstar-agent-kit/plugins/antigravity'), { recursive: true })
  for (const dir of ['.claude-plugin', '.codex-plugin', 'plugins/antigravity'])
    writeFileSync(join(cwd, 'wolfstar-agent-kit', dir, 'plugin.json'), JSON.stringify({ version: '1.0.0' }))
  writeFileSync(
    join(cwd, 'wolfstar-agent-kit/.claude-plugin/plugin.windows.json'),
    JSON.stringify({ version: '1.0.0' }),
  )
  writeFileSync(join(cwd, '.claude-plugin/marketplace.json'), JSON.stringify({ plugins: [{ version: '1.0.0' }] }))
  git('add', '.')
  git('commit', '--quiet', '-m', 'chore: initial commit')
  const commit = (message: string) => git('commit', '--quiet', '--allow-empty', '-m', message)
  const preview = (...args: string[]) =>
    spawnSync(process.execPath, ['--experimental-strip-types', script, ...args], { cwd, encoding: 'utf8' })
  return { cwd, git, commit, preview }
}

afterEach(() => {
  for (const path of fixtures.splice(0)) rmSync(path, { recursive: true, force: true })
})

it('groups only unreleased commits and leaves the repository unchanged', () => {
  const { git, commit, preview } = fixture()
  commit('chore: release v1.0.0')
  commit('feat(cli): add preview')
  commit('fix: repair output')
  commit('chore: update tools')
  commit('docs: explain usage')
  commit('Refresh examples')
  const head = git('rev-parse', 'HEAD')
  const result = preview('minor', '--dry-run')
  expect(result.status).toBe(0)
  expect(result.stdout).toContain('v1.0.0 → v1.1.0')
  expect(result.stdout).toMatch(/feat \(1\)[\s\S]*feat\(cli\): add preview/)
  expect(result.stdout).toMatch(/fix \(1\)[\s\S]*fix: repair output/)
  expect(result.stdout).toMatch(/chore \(1\)[\s\S]*chore: update tools/)
  expect(result.stdout).toMatch(/docs \(1\)[\s\S]*docs: explain usage/)
  expect(result.stdout).toMatch(/other \(1\)[\s\S]*Refresh examples/)
  expect(result.stdout).not.toContain('initial commit')
  expect(git('rev-parse', 'HEAD')).toBe(head)
  expect(git('status', '--porcelain')).toBe('')
  expect(git('tag', '--list')).toBe('')
})

it('puts breaking markers and footers first without duplicating commits', () => {
  const { commit, preview } = fixture()
  commit('chore: release v1.0.0')
  commit('feat(api)!: remove old API')
  commit('fix: change defaults\n\nBREAKING CHANGE: configure the new default')
  commit('chore: remove option\n\nBREAKING-CHANGE: use the replacement')
  const result = preview('major', '--dry-run')
  expect(result.status).toBe(0)
  expect(result.stdout).toContain('breaking change (3)')
  expect(result.stdout).toContain('configure the new default')
  expect(result.stdout).toContain('use the replacement')
  expect(result.stdout.match(/remove old API/g)).toHaveLength(1)
  expect(result.stdout).not.toContain('\nfeat (')
  expect(result.stdout).not.toContain('\nfix (')
})

it('uses the nearest reachable release tag, ignoring unrelated tags', () => {
  const { commit, preview } = fixture()
  commit('chore: release v0.9.0 (#3)')
  commit('feat: released already')
  commit('chore: release v1.0.0')
  commit('fix: pending change')
  commit('chore: release notes for the docs')
  const result = preview('patch', '--dry-run')
  expect(result.stdout).toContain('v1.0.0 → v1.0.1')
  expect(result.stdout).toContain('pending change')
  expect(result.stdout).not.toContain('released already')
})

it('shows initial history when no release tag exists and explains empty releases', () => {
  const { commit, preview } = fixture()
  expect(preview('patch', '--dry-run').stdout).toContain('chore: initial commit')
  commit('chore: release v1.0.0')
  expect(preview('patch', '--dry-run').stdout).toContain('No commits since v1.0.0.')
})

it('shows uncommitted paths without changing them during a dry run', () => {
  const { cwd, git, preview } = fixture()
  writeFileSync(join(cwd, 'pending.txt'), 'pending')
  const before = git('status', '--porcelain')
  expect(preview('patch', '--dry-run').stdout).toContain('?? pending.txt')
  expect(git('status', '--porcelain')).toBe(before)
})

// A PATH without the real ghbot, so a test never reaches GitHub.
const pathWithoutGhbot = (process.env.PATH ?? '')
  .split(delimiter)
  .filter((dir) => !existsSync(join(dir, 'ghbot')))
  .join(delimiter)

function releaseFixture(ghbot: 'on-path' | 'function' | 'missing' = 'on-path') {
  const base = fixture()
  const remote = mkdtempSync(join(tmpdir(), 'release-remote-'))
  const bin = mkdtempSync(join(tmpdir(), 'release-bin-'))
  fixtures.push(remote, bin)
  execFileSync('git', ['init', '--quiet', '--bare', remote])
  const calls = join(bin, 'calls')
  const record = (exit: number) => `printf '%s\\n' "$@" > '${calls}'\n  return ${exit} 2>/dev/null || exit ${exit}`
  const install = (exit: number) => {
    if (ghbot === 'on-path') writeFileSync(join(bin, 'ghbot'), `#!/bin/sh\n${record(exit)}\n`, { mode: 0o755 })
    // scripts/setup-ghbot.sh installs a shell function, not an executable.
    if (ghbot === 'function') writeFileSync(join(bin, 'ghbot.sh'), `ghbot() {\n  ${record(exit)}\n}\n`)
  }
  install(0)
  base.git('branch', '-M', 'main')
  base.git('config', 'core.hooksPath', '/dev/null')
  base.git('remote', 'add', 'origin', remote)
  base.git('push', '--quiet', '-u', 'origin', 'main')
  base.commit('chore: release v1.0.0')
  base.commit('feat: add release preview')
  const release = (...args: string[]) =>
    spawnSync(process.execPath, ['--experimental-strip-types', script, ...args], {
      cwd: base.cwd,
      encoding: 'utf8',
      env: { ...process.env, PATH: `${bin}${delimiter}${pathWithoutGhbot}`, WOLFSTAR_GHBOT_HOME: bin },
    })
  const onRemote = (...args: string[]) =>
    execFileSync('git', ['--git-dir', remote, ...args], { encoding: 'utf8' }).trim()
  return { ...base, release, onRemote, calls, install }
}

it('pushes the release branch, opens a pull request, and leaves main alone', () => {
  const { git, release, onRemote, calls } = releaseFixture()
  git('switch', '--quiet', '-c', 'chore/release')
  const main = onRemote('rev-parse', 'main')
  const result = release('minor')
  expect(result.status, result.stderr).toBe(0)
  expect(result.stdout.indexOf('feat (1)')).toBeLessThan(result.stdout.indexOf('Bumping'))
  expect(onRemote('rev-parse', 'main')).toBe(main)
  expect(onRemote('tag', '--list')).toBe('')
  expect(git('tag', '--list')).toBe('')
  for (const manifest of [
    '.claude-plugin/plugin.json',
    '.claude-plugin/plugin.windows.json',
    '.codex-plugin/plugin.json',
    'plugins/antigravity/plugin.json',
  ]) {
    // Only the version changes, so the formatter has nothing to complain about.
    expect(onRemote('show', `chore/release:wolfstar-agent-kit/${manifest}`)).toBe('{"version":"1.1.0"}')
  }
  const call = readFileSync(calls, 'utf8')
  expect(call).toContain('pr\ncreate\n')
  expect(call).toContain('--base\nmain\n')
  expect(call).toContain('--head\nchore/release\n')
  expect(call).toContain('--title\nchore: release v1.1.0\n')
  expect(call).toContain('feat: add release preview')
})

it('refuses to release from main', () => {
  const { git, release, calls } = releaseFixture()
  const head = git('rev-parse', 'HEAD')
  const result = release('patch')
  expect(result.status).toBe(1)
  expect(result.stderr).toContain('wt switch --create')
  expect(git('rev-parse', 'HEAD')).toBe(head)
  expect(git('status', '--porcelain')).toBe('')
  expect(existsSync(calls)).toBe(false)
})

it('refuses to release with uncommitted files', () => {
  const { cwd, git, release, calls } = releaseFixture()
  git('switch', '--quiet', '-c', 'chore/release')
  writeFileSync(join(cwd, 'mise.toml'), 'pending')
  const head = git('rev-parse', 'HEAD')
  const result = release('patch')
  expect(result.status).toBe(1)
  expect(result.stderr).toContain('mise.toml')
  expect(git('rev-parse', 'HEAD')).toBe(head)
  expect(existsSync(calls)).toBe(false)
})

it('resumes the same version after the pull request failed to open', () => {
  const { git, release, onRemote, calls, install } = releaseFixture()
  git('switch', '--quiet', '-c', 'chore/release')
  install(1)
  const failed = release('patch')
  expect(failed.status).not.toBe(0)
  expect(failed.stdout).not.toContain('Opened')
  install(0)
  const result = release('patch')
  expect(result.status, result.stderr).toBe(0)
  expect(onRemote('show', 'chore/release:wolfstar-agent-kit/.claude-plugin/plugin.json')).toBe('{"version":"1.0.1"}')
  const call = readFileSync(calls, 'utf8')
  expect(call).toContain('chore: release v1.0.1')
  expect(call).toContain('feat: add release preview')
})

it('opens the pull request through the installed ghbot shell function', () => {
  const { git, release, calls } = releaseFixture('function')
  git('switch', '--quiet', '-c', 'chore/release')
  const result = release('patch')
  expect(result.status, result.stderr).toBe(0)
  expect(readFileSync(calls, 'utf8')).toContain('chore: release v1.0.1')
})

it('changes nothing when ghbot is not installed', () => {
  const { git, release } = releaseFixture('missing')
  git('switch', '--quiet', '-c', 'chore/release')
  const head = git('rev-parse', 'HEAD')
  const result = release('patch')
  expect(result.status).toBe(1)
  expect(result.stderr).toContain('setup-ghbot')
  expect(git('rev-parse', 'HEAD')).toBe(head)
  expect(git('status', '--porcelain')).toBe('')
})
