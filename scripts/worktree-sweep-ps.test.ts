// The PowerShell worktree sweep, driven through pwsh over real Git repositories.
// Worktrunk is replaced by a shim that removes the worktree and its branch, so
// the suite runs without the binary. worktree-sweep.test.sh drives the real wt
// through the bash sweep. The /proc based process check runs on Linux only.
import { execFileSync, spawn, spawnSync, type ChildProcess } from 'node:child_process'
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { afterAll, beforeAll, describe, expect, it } from 'vitest'

const windows = process.platform === 'win32'
const pwsh = process.env.WOLFSTAR_PWSH ?? 'pwsh'
// The absolute binary path, so a case that narrows PATH still starts PowerShell, installed by mise or not.
const probe = spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', '[Environment]::ProcessPath'], {
  encoding: 'utf8',
})
const available = probe.status === 0
const binary = available ? probe.stdout.trim() : pwsh
// CI must run these, so a missing pwsh there is a failure rather than a skip.
if (!available && process.env.CI) throw new Error(`PowerShell 7 is required in CI: ${pwsh}`)

const sweep = resolve('scripts/worktree-sweep.ps1')

const root = mkdtempSync(join(tmpdir(), 'wolfstar-sweep-ps-'))
const origin = join(root, 'origin.git')
const repository = join(root, 'projects', 'example')
const shim = join(root, 'wt-shim.sh')
const logFile = join(root, 'logs', 'sweep.log')
const children: ChildProcess[] = []

const git = (cwd: string, ...args: string[]) =>
  execFileSync('git', ['-C', cwd, '-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid', ...args], {
    encoding: 'utf8',
    env: { ...process.env, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' },
  }).trim()

// The path git gives a linked worktree, as `git worktree list` prints it.
const worktrees = new Map<string, string>()

function addWorktree(branch: string, directory = branch.replaceAll('/', '-')): string {
  const path = join(root, 'projects', `example.${directory}`)
  git(repository, 'worktree', 'add', '--quiet', '-b', branch, path, 'main')
  worktrees.set(branch, path)
  return path
}

function commit(cwd: string, file: string, content: string) {
  writeFileSync(join(cwd, file), `${content}\n`)
  git(cwd, 'add', file)
  git(cwd, 'commit', '--quiet', '-m', content)
}

// Lands a branch on main as a cherry-pick, so only the patch proves it integrated.
function integrate(path: string, branch: string, file: string) {
  commit(path, file, `change ${file}`)
  git(repository, 'cherry-pick', '--quiet', branch)
  git(repository, 'push', '--quiet', 'origin', 'main')
}

function run(args: string[], env: Record<string, string> = {}) {
  const result = spawnSync(binary, ['-NoProfile', '-NonInteractive', '-File', sweep, ...args], {
    encoding: 'utf8',
    env: { ...process.env, WORKTREE_SWEEP_WT: shim, ...env },
  })
  return { status: result.status, stdout: result.stdout, stderr: result.stderr }
}

const line = (output: string, prefix: string) =>
  output
    .split('\n')
    .find((entry) => entry.startsWith(prefix))
    ?.split('\t')

const paths = {
  integrated: '',
  unintegrated: '',
  dirty: '',
  claimed: '',
  desktop: '',
  running: '',
  modules: '',
  seeded: '',
  edited: '',
  stray: '',
}

describe.skipIf(!available || windows)('worktree sweep (PowerShell)', () => {
  beforeAll(() => {
    mkdirSync(join(root, 'projects'), { recursive: true })
    git(root, 'init', '--quiet', '--bare', '--initial-branch=main', origin)
    execFileSync('git', ['clone', '--quiet', origin, repository])
    writeFileSync(join(repository, '.gitignore'), 'node_modules/\n.nuxt/\n.env\nscratch/\n')
    commit(repository, 'base.txt', 'base')
    git(repository, 'add', '.gitignore')
    git(repository, 'commit', '--quiet', '-m', 'ignore')
    git(repository, 'push', '--quiet', '-u', 'origin', 'main')
    writeFileSync(join(repository, '.env'), 'TOKEN=primary\n')

    // wt removes the worktree and deletes its integrated branch, as the shim does.
    writeFileSync(
      shim,
      `#!/bin/sh
# wt -C REPOSITORY remove --foreground --format=json BRANCH
repository=$2
branch=$6
path=$(git -C "$repository" worktree list --porcelain | awk -v b="refs/heads/$branch" '/^worktree /{p=substr($0,10)} $0=="branch " b {print p}')
git -C "$repository" worktree remove "$path" && git -C "$repository" branch -D "$branch" >/dev/null
`,
    )
    chmodSync(shim, 0o755)

    paths.integrated = addWorktree('integrated')
    integrate(paths.integrated, 'integrated', 'integrated.txt')

    paths.unintegrated = addWorktree('unintegrated')
    commit(paths.unintegrated, 'unintegrated.txt', 'unintegrated')

    paths.dirty = addWorktree('dirty')
    writeFileSync(join(paths.dirty, 'dirty.txt'), 'dirty\n')

    paths.claimed = addWorktree('claimed')
    const claims = join(repository, '.git', 'wolfstar-agent-kit', 'worktree-claims')
    mkdirSync(claims, { recursive: true })
    writeFileSync(
      join(claims, 'one.json'),
      JSON.stringify({ worktree: paths.claimed, durable: false, expires_epoch: Math.floor(Date.now() / 1000) + 600 }),
    )

    paths.desktop = addWorktree('agent/session-12345678-1234-1234-1234-123456789abc')

    paths.running = addWorktree('running')
    mkdirSync(join(paths.running, 'nested'))
    children.push(spawn('sleep', ['300'], { cwd: join(paths.running, 'nested'), stdio: 'ignore' }))

    // Regenerable ignored directories never keep a worktree.
    paths.modules = addWorktree('modules')
    mkdirSync(join(paths.modules, 'node_modules', 'pkg'), { recursive: true })
    writeFileSync(join(paths.modules, 'node_modules', 'pkg', 'index.js'), 'x\n')
    mkdirSync(join(paths.modules, '.nuxt'))
    writeFileSync(join(paths.modules, '.nuxt', 'app.js'), 'x\n')
    commit(paths.modules, 'modules.txt', 'modules')
    git(repository, 'cherry-pick', '--quiet', 'modules')
    git(repository, 'push', '--quiet', 'origin', 'main')

    // An ignored file that matches the primary checkout is a seeded copy.
    paths.seeded = addWorktree('seeded')
    writeFileSync(join(paths.seeded, '.env'), 'TOKEN=primary\n')
    commit(paths.seeded, 'seeded.txt', 'seeded')
    git(repository, 'cherry-pick', '--quiet', 'seeded')
    git(repository, 'push', '--quiet', 'origin', 'main')

    // One that differs may hold work nobody saved.
    paths.edited = addWorktree('edited')
    writeFileSync(join(paths.edited, '.env'), 'TOKEN=edited\n')
    mkdirSync(join(paths.edited, 'scratch'))
    writeFileSync(join(paths.edited, 'scratch', 'notes.txt'), 'notes\n')
    commit(paths.edited, 'edited.txt', 'edited')
    git(repository, 'cherry-pick', '--quiet', 'edited')
    git(repository, 'push', '--quiet', 'origin', 'main')

    // T3 Code leaves its branches behind after it removes a worktree.
    git(repository, 'branch', 't3/finished', 'main')
    git(repository, 'branch', 't3code/finished', 'main')
    git(repository, 'branch', 't3/unmerged', 'main')
    git(repository, 'update-ref', 'refs/heads/t3/unmerged', commitOnly('unmerged-work'))
    git(repository, 'branch', 'feature/merged', 'main')
    paths.stray = addWorktree('t3/in-use')
    writeFileSync(join(paths.stray, 'draft.txt'), 'draft\n')
    git(repository, 'fetch', '--quiet', 'origin')
  })

  afterAll(() => {
    for (const child of children) child.kill()
    rmSync(root, { recursive: true, force: true })
  })

  it('reports every decision without removing anything', () => {
    const { stdout, status } = run(['--days', '0', join(root, 'projects')])
    const kept = (path: string, reason: string) => expect(stdout).toContain(`kept\t${path}\treason=${reason}`)

    expect(stdout).toContain(`ready\t${paths.integrated}\tbranch=integrated`)
    expect(stdout).toContain(`ready\t${paths.modules}\tbranch=modules`)
    expect(stdout).toContain(`ready\t${paths.seeded}\tbranch=seeded`)
    kept(paths.unintegrated, 'not-integrated')
    kept(paths.dirty, 'dirty')
    kept(paths.claimed, 'claimed')
    kept(paths.desktop, 'desktop-session')
    kept(paths.running, 'active-process')
    expect(line(stdout, `kept\t${paths.edited}`)?.slice(2)).toEqual([
      'reason=ignored-files',
      expect.stringMatching(/^files=.*\.env.*scratch\//),
    ])
    expect(stdout).toContain(`branch-ready\t${repository}\tbranch=t3/finished`)
    expect(stdout).toContain(`branch-ready\t${repository}\tbranch=t3code/finished`)
    expect(stdout).toContain('branch=t3/unmerged\treason=not-integrated')
    expect(stdout).toContain(`branch-ready\t${repository}\tbranch=feature/merged`)
    expect(stdout).not.toContain('branch=main')
    expect(stdout).not.toContain('branch=t3/in-use')
    expect(status).toBe(0)
    for (const path of Object.values(paths)) expect(existsSync(path)).toBe(true)
    expect(git(repository, 'branch', '--list', 't3/finished')).toContain('t3/finished')
  })

  it('never offers the default branch, even when the primary checkout sits on another branch', () => {
    git(repository, 'checkout', '--quiet', '-b', 'holder')
    try {
      const { stdout } = run(['--days', '0', join(root, 'projects')])
      expect(stdout).not.toContain('branch=main')
      expect(stdout).toContain(`branch-ready\t${repository}\tbranch=feature/merged`)
    } finally {
      git(repository, 'checkout', '--quiet', 'main')
      git(repository, 'branch', '-D', 'holder')
    }
  })

  it('removes only what the dry run named', () => {
    const { stdout, status } = run(['--apply', '--days', '0', join(root, 'projects')])

    expect(stdout).toContain(`removed\t${paths.integrated}`)
    expect(stdout).toContain(`branch-removed\t${repository}\tbranch=t3/finished`)
    expect(stdout).toMatch(
      /summary\trepos=1\tworktrees=\d+\told=\d+\tready=3\tremoved=3\tkept=\d+\tbranches_ready=3\tbranches_removed=3\terrors=0/,
    )
    expect(status).toBe(0)

    for (const gone of [paths.integrated, paths.modules, paths.seeded]) expect(existsSync(gone)).toBe(false)
    for (const kept of [
      paths.unintegrated,
      paths.dirty,
      paths.claimed,
      paths.desktop,
      paths.running,
      paths.edited,
      paths.stray,
    ])
      expect(existsSync(kept)).toBe(true)

    const branches = git(repository, 'branch', '--format=%(refname:short)').split('\n')
    expect(branches).not.toContain('t3/finished')
    expect(branches).not.toContain('t3code/finished')
    expect(branches).not.toContain('feature/merged')
    expect(branches).toContain('main')
    expect(branches).toEqual(expect.arrayContaining(['t3/unmerged', 't3/in-use', 'unintegrated']))
  })

  it('keeps a worktree younger than the number of days', () => {
    const { stdout } = run(['--days', '1', join(root, 'projects')])
    expect(stdout).toContain('old=0')
    expect(stdout).not.toContain('ready\t')
  })

  it('appends the report to a log file', () => {
    const { status } = run(['--days', '0', '--log', logFile, join(root, 'projects')])
    const text = readFileSync(logFile, 'utf8')
    expect(status).toBe(0)
    expect(text).toMatch(/^start\t.*\tmode=dry-run/m)
    expect(text).toMatch(/^summary\t/m)
  })

  it('refuses a missing root, a bad day count and an unknown option', () => {
    expect(run([join(root, 'absent')]).status).toBe(1)
    expect(run(['--days', 'many']).status).toBe(2)
    expect(run(['--force']).status).toBe(2)
  })

  it('stops without Worktrunk', () => {
    const result = run([join(root, 'projects')], { WORKTREE_SWEEP_WT: '', PATH: '/usr/bin:/bin' })
    expect(result.status).toBe(1)
    expect(result.stderr).toContain('Worktrunk is not installed')
  })
})

// A commit that no branch holds, whose tree differs from main's, so a branch can
// point at unmerged work.
function commitOnly(message: string): string {
  const env = { ...process.env, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' }
  const blob = execFileSync('git', ['-C', repository, 'hash-object', '-w', '--stdin'], {
    input: `${message}\n`,
    encoding: 'utf8',
    env,
  }).trim()
  const tree = execFileSync('git', ['-C', repository, 'mktree'], {
    input: `100644 blob ${blob}\twork.txt\n`,
    encoding: 'utf8',
    env,
  }).trim()
  return git(repository, 'commit-tree', tree, '-p', 'main', '-m', message)
}
