// The Windows task installer, driven through pwsh. Registering the task needs
// Windows Task Scheduler, so these cases cover the parts that run anywhere: the
// command line the task runs, the copy of the sweep script, and the refusals.
import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { afterEach, describe, expect, it } from 'vitest'

const windows = process.platform === 'win32'
const pwsh = process.env.WOLFSTAR_PWSH ?? 'pwsh'
const available =
  spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', '$PSVersionTable.PSVersion.Major']).status === 0
// CI must run these, so a missing pwsh there is a failure rather than a skip.
if (!available && process.env.CI) throw new Error(`PowerShell 7 is required in CI: ${pwsh}`)

const installer = resolve('scripts/worktree-sweep-task.ps1')
const quote = (value: string) => `'${value.replaceAll("'", "''")}'`

const roots: string[] = []
afterEach(() => roots.splice(0).forEach((root) => rmSync(root, { recursive: true, force: true })))

function home() {
  const root = mkdtempSync(join(tmpdir(), 'wolfstar-sweep-task-'))
  roots.push(root)
  return root
}

// Dot sources the installer and evaluates one expression with HOME redirected.
function evaluate(expression: string, userHome: string) {
  const result = spawnSync(
    pwsh,
    ['-NoProfile', '-NonInteractive', '-Command', `. ${quote(installer)}; ${expression}`],
    {
      encoding: 'utf8',
      env: { ...process.env, HOME: userHome, USERPROFILE: userHome, LOCALAPPDATA: join(userHome, 'AppData', 'Local') },
    },
  )
  return { status: result.status, stdout: result.stdout.trim(), stderr: result.stderr.trim() }
}

function run(args: string[], userHome = home()) {
  const result = spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-File', installer, ...args], {
    encoding: 'utf8',
    env: { ...process.env, HOME: userHome, USERPROFILE: userHome, LOCALAPPDATA: join(userHome, 'AppData', 'Local') },
  })
  return { status: result.status, stdout: result.stdout, stderr: result.stderr }
}

describe.skipIf(!available)('worktree sweep task installer', () => {
  it('builds the dry-run command line with every path quoted', () => {
    const { stdout, status } = evaluate(
      "Get-SweepTaskArguments 'C:\\Users\\Red Star\\.local\\bin\\git-worktree-sweep.ps1' 'D:\\my codes' 'C:\\logs\\sweep.log' 1 $false",
      home(),
    )
    expect(status).toBe(0)
    expect(stdout).toBe(
      '-NoProfile -NonInteractive -WindowStyle Hidden -File "C:\\Users\\Red Star\\.local\\bin\\git-worktree-sweep.ps1" --days 1 --log "C:\\logs\\sweep.log" "D:\\my codes"',
    )
  })

  it('adds --apply only when asked', () => {
    const { stdout } = evaluate("Get-SweepTaskArguments 'a.ps1' 'D:\\codes' 'l.log' 3 $true", home())
    expect(stdout).toBe(
      '-NoProfile -NonInteractive -WindowStyle Hidden -File "a.ps1" --apply --days 3 --log "l.log" "D:\\codes"',
    )
  })

  it('places the script and the log under the home directory', () => {
    const userHome = home()
    const { stdout } = evaluate('Get-InstalledSweepPath; Get-SweepLogPath', userHome)
    const [script, log] = stdout.split('\n').map((entry) => entry.trim())
    expect(script).toBe(join(userHome, '.local', 'bin', 'git-worktree-sweep.ps1'))
    expect(log).toContain('wolfstar-agent-kit')
    expect(log.endsWith('worktree-sweep.log')).toBe(true)
  })

  it('replaces the installed script and leaves no partial copy', () => {
    const userHome = home()
    const source = join(userHome, 'source.ps1')
    const target = join(userHome, 'bin', 'nested', 'git-worktree-sweep.ps1')
    writeFileSync(source, 'one\n')
    expect(evaluate(`Install-SweepScript ${quote(source)} ${quote(target)}`, userHome).status).toBe(0)
    expect(readFileSync(target, 'utf8')).toBe('one\n')

    writeFileSync(source, 'two\n')
    expect(evaluate(`Install-SweepScript ${quote(source)} ${quote(target)}`, userHome).status).toBe(0)
    expect(readFileSync(target, 'utf8')).toBe('two\n')
    expect(readdirSync(join(userHome, 'bin', 'nested'))).toEqual(['git-worktree-sweep.ps1'])
  })

  it('needs a root, a valid time and a valid day count', () => {
    expect(run(['update']).status).toBe(2)
    expect(run(['update', '--root']).status).toBe(2)
    expect(run(['update', '--root', tmpdir(), '--at', '25:00']).status).toBe(2)
    expect(run(['update', '--root', tmpdir(), '--days', 'many']).status).toBe(2)
    expect(run(['update', '--root', tmpdir(), '--force']).status).toBe(2)
    expect(run(['status', 'extra']).status).toBe(2)
    expect(run([]).status).toBe(2)
    // Seven PowerShell starts in a row: about 5 s on a loaded Windows runner, so the default budget is too tight.
  }, 30_000)

  it.skipIf(windows)('refuses to register a task outside Windows', () => {
    const root = home()
    mkdirSync(join(root, 'projects'))
    for (const args of [['update', '--root', join(root, 'projects')], ['status'], ['remove']]) {
      const result = run(args, root)
      expect(result.status).toBe(1)
      expect(result.stderr).toContain('Windows Task Scheduler')
    }
    // HOME points at root, so a refused install must not have copied the script.
    // pwsh itself creates .local/share/powershell, so look only at the install path.
    expect(existsSync(join(root, '.local', 'bin'))).toBe(false)
  })
})
