// ghbot and its installers, in bash and PowerShell. Each shell runs the same
// table against a fake `op` and a fake `gh` that record what they were given.
// The bash half runs where bash is the system shell; the PowerShell half runs
// wherever pwsh is installed, and fails in CI when it is not.
import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { afterEach, describe, expect, it } from 'vitest'

const windows = process.platform === 'win32'
const pwsh = process.env.WOLFSTAR_PWSH ?? 'pwsh'
const pwshAvailable =
  spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', '$PSVersionTable.PSVersion.Major']).status === 0
if (!pwshAvailable && process.env.CI) throw new Error(`PowerShell 7 is required in CI: ${pwsh}`)
const bashAvailable = !windows && spawnSync('bash', ['-c', 'true']).status === 0

const ghbotSh = resolve('scripts/ghbot.sh')
const ghbotPs1 = resolve('scripts/ghbot.ps1')
const setupSh = resolve('scripts/setup-ghbot.sh')
const setupPs1 = resolve('scripts/setup-ghbot.ps1')
const BEGIN = '# >>> wolfstar-agent-kit ghbot >>>'

const roots: string[] = []
afterEach(() => roots.splice(0).forEach((root) => rmSync(root, { recursive: true, force: true })))

function temporaryRoot() {
  const root = mkdtempSync(join(tmpdir(), 'ghbot-'))
  roots.push(root)
  return root
}

// A directory that is a Git repository whose origin points at `remote`.
function repository(root: string, name: string, remote?: string) {
  const directory = join(root, name)
  mkdirSync(directory, { recursive: true })
  spawnSync('git', ['init', '-q'], { cwd: directory })
  if (remote) spawnSync('git', ['remote', 'add', 'origin', remote], { cwd: directory })
  return directory
}

interface Outcome {
  status: number | null
  stderr: string
  stdout: string
  ghArgs: string | null
  ghToken: string | null
  ghRepo: string | null
  opCalls: string | null
}

const read = (path: string) => (existsSync(path) ? readFileSync(path, 'utf8').replace(/\r\n/g, '\n').trimEnd() : null)

function outcome(root: string, result: ReturnType<typeof spawnSync>): Outcome {
  const gh = read(join(root, 'gh.txt'))
  return {
    status: result.status,
    stderr: String(result.stderr).replace(/\r\n/g, '\n'),
    stdout: String(result.stdout).replace(/\r\n/g, '\n'),
    ghArgs: gh?.match(/^args:(.*)$/m)?.[1] ?? null,
    ghToken: gh?.match(/^token:(.*)$/m)?.[1] ?? null,
    ghRepo: gh?.match(/^repo:(.*)$/m)?.[1] ?? null,
    opCalls: read(join(root, 'op.txt')),
  }
}

function runBash(cwd: string, args: string[], extra: Record<string, string> = {}): Outcome {
  const root = temporaryRoot()
  const bin = join(root, 'bin')
  mkdirSync(bin)
  writeFileSync(
    join(bin, 'op'),
    `#!/bin/sh\nprintf '%s\\n' "$*" >> "${root}/op.txt"\n[ -n "$OP_FAIL" ] && exit 1\nprintf 'token-fixture\\r\\n'\n`,
    { mode: 0o755 },
  )
  writeFileSync(
    join(bin, 'gh'),
    `#!/bin/sh\nprintf 'args:%s\\ntoken:%s\\nrepo:%s\\n' "$*" "\${GH_TOKEN:-}" "\${GH_REPO:-}" > "${root}/gh.txt"\n`,
    { mode: 0o755 },
  )
  const result = spawnSync(
    'bash',
    ['-c', `. "${ghbotSh}"; ghbot "$@"; code=$?; echo "after:\${GH_TOKEN:-}"; exit $code`, '_', ...args],
    { cwd, env: { ...process.env, PATH: `${bin}:${process.env.PATH}`, GH_TOKEN: '', ...extra }, encoding: 'utf8' },
  )
  return outcome(root, result)
}

function runPwsh(cwd: string, args: string[], extra: Record<string, string> = {}): Outcome {
  const root = temporaryRoot()
  const quote = (value: string) => `'${value.replaceAll("'", "''")}'`
  const script = [
    `. ${quote(ghbotPs1)}`,
    `function op { Add-Content -LiteralPath ${quote(join(root, 'op.txt'))} -Value ($args -join ' '); if ($env:OP_FAIL) { $global:LASTEXITCODE = 1; return }; $global:LASTEXITCODE = 0; 'token-fixture' }`,
    `function gh { Set-Content -LiteralPath ${quote(join(root, 'gh.txt'))} -Value ('args:' + ($args -join ' ') + [Environment]::NewLine + 'token:' + $env:GH_TOKEN + [Environment]::NewLine + 'repo:' + $env:GH_REPO); $global:LASTEXITCODE = 0 }`,
    `$a = @(${quote(JSON.stringify(args))} | ConvertFrom-Json)`,
    `ghbot @a`,
    `$code = if ($null -eq $LASTEXITCODE) { 0 } else { $LASTEXITCODE }`,
    `'after:' + $env:GH_TOKEN`,
    `exit $code`,
  ].join('\n')
  const result = spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', script], {
    cwd,
    env: { ...process.env, GH_TOKEN: '', ...extra },
    encoding: 'utf8',
  })
  return outcome(root, result)
}

type Runner = (cwd: string, args: string[], extra?: Record<string, string>) => Outcome

function behaviour(name: string, run: Runner) {
  describe(`ghbot in ${name}`, () => {
    it('runs gh with the token for a wolfstar-project repository, then forgets it', () => {
      const result = run(tmpdir(), ['-R', 'wolfstar-project/wolfstar.rocks', 'pr', 'view', '829'])
      expect(result.ghArgs).toBe('-R wolfstar-project/wolfstar.rocks pr view 829')
      expect(result.ghToken).toBe('token-fixture')
      expect(result.opCalls).toContain('item get github-wolfstar-personal-token')
      expect(result.opCalls).toContain('label=credenziale')
      expect(result.stdout).toContain('after:\n')
      expect(result.status).toBe(0)
    })

    it('takes the owner from origin, including the wolfstarbot SSH alias', () => {
      const root = temporaryRoot()
      const directory = repository(root, 'kit', 'git@github-wolfstarbot:wolfstar-project/wolfstar-agent-kit.git')
      const result = run(directory, ['pr', 'create'])
      expect(result.ghArgs).toBe('pr create')
      expect(result.ghToken).toBe('token-fixture')
    })

    it('pins gh to origin so a second remote cannot redirect the command', () => {
      const root = temporaryRoot()
      const directory = repository(root, 'kit', 'git@github.com:wolfstar-project/wolfstar-agent-kit.git')
      spawnSync('git', ['remote', 'add', 'upstream', 'git@github.com:someone/else-kit.git'], { cwd: directory })
      const result = run(directory, ['pr', 'view', '49'])
      expect(result.ghRepo).toBe('wolfstar-project/wolfstar-agent-kit')
      expect(run(tmpdir(), ['-R', 'wolfstar-project/x', 'pr', 'view', '1']).ghRepo).toBe('')
    })

    it('follows GH_REPO from the environment and checks its owner', () => {
      const allowed = run(tmpdir(), ['pr', 'view', '1'], { GH_REPO: 'wolfstar-project/x' })
      expect(allowed.ghArgs).toBe('pr view 1')
      const refused = run(tmpdir(), ['pr', 'view', '1'], { GH_REPO: 'other/x' })
      expect(refused.ghArgs).toBeNull()
      expect(refused.stderr).toContain('only wolfstar-project repositories')
    })

    it.each([
      ['-R other/repo', ['-R', 'other/repo', 'pr', 'list']],
      ['--repo other/repo', ['--repo', 'other/repo', 'pr', 'list']],
      ['--repo=other/repo', ['--repo=other/repo', 'pr', 'list']],
      ['a URL of another owner', ['-R', 'https://github.com/other/repo', 'pr', 'list']],
    ])('refuses %s without reading the token', (_label, args) => {
      const result = run(tmpdir(), args)
      expect(result.status).not.toBe(0)
      expect(result.stderr).toContain('only wolfstar-project repositories')
      expect(result.opCalls).toBeNull()
      expect(result.ghArgs).toBeNull()
    })

    it('refuses a repository of another owner and a directory that is no repository', () => {
      const root = temporaryRoot()
      const other = repository(root, 'other', 'git@github.com:someone/else.git')
      const none = join(root, 'plain')
      mkdirSync(none)
      for (const directory of [other, none]) {
        const result = run(directory, ['pr', 'list'])
        expect(result.stderr).toContain('only wolfstar-project repositories')
        expect(result.ghArgs).toBeNull()
      }
    })

    it('answers whoami anywhere through the API', () => {
      const result = run(tmpdir(), ['whoami'])
      expect(result.ghArgs).toBe('api user --jq .login')
      expect(result.ghToken).toBe('token-fixture')
    })

    it('does not run gh when 1Password cannot give the token', () => {
      const result = run(tmpdir(), ['-R', 'wolfstar-project/x', 'pr', 'list'], { OP_FAIL: '1' })
      expect(result.status).not.toBe(0)
      expect(result.stderr).toContain('could not read the token from 1Password')
      expect(result.ghArgs).toBeNull()
    })

    it('honours WOLFSTAR_GHBOT_OWNER', () => {
      const result = run(tmpdir(), ['-R', 'other/repo', 'pr', 'list'], { WOLFSTAR_GHBOT_OWNER: 'other' })
      expect(result.ghArgs).toBe('-R other/repo pr list')
    })
  })
}

describe.skipIf(!bashAvailable)('bash', () => behaviour('bash', runBash))
describe.skipIf(!pwshAvailable)('powershell', () => behaviour('PowerShell', runPwsh))

describe.skipIf(!pwshAvailable)('ghbot typed at a PowerShell prompt', () => {
  it('keeps a comma list such as --json number,title as one argument', () => {
    const root = temporaryRoot()
    const quote = (value: string) => `'${value.replaceAll("'", "''")}'`
    const script = [
      `. ${quote(ghbotPs1)}`,
      `function op { $global:LASTEXITCODE = 0; 'token-fixture' }`,
      `function gh { Set-Content -LiteralPath ${quote(join(root, 'gh.txt'))} -Value ('args:' + ($args -join '|')); $global:LASTEXITCODE = 0 }`,
      `ghbot -R wolfstar-project/x pr list --json number,title,url --limit 5`,
    ].join('\n')
    spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-Command', script], { encoding: 'utf8' })
    expect(read(join(root, 'gh.txt'))).toBe('args:-R|wolfstar-project/x|pr|list|--json|number,title,url|--limit|5')
  })
})

describe.skipIf(!bashAvailable)('setup-ghbot.sh', () => {
  it('installs one block, keeps the rest of the profile, and uninstalls cleanly', () => {
    const root = temporaryRoot()
    const profile = join(root, 'bashrc')
    const home = join(root, 'home')
    writeFileSync(profile, 'export KEEP=1\n')
    const env = { ...process.env, WOLFSTAR_GHBOT_HOME: home }
    const run = (...args: string[]) =>
      spawnSync('bash', [setupSh, '--profile', profile, ...args], { env, encoding: 'utf8' })

    expect(run().status).toBe(0)
    expect(run().status).toBe(0)
    const installed = readFileSync(profile, 'utf8')
    expect(installed.split(BEGIN)).toHaveLength(2)
    expect(installed).toContain('export KEEP=1')
    expect(existsSync(join(home, 'ghbot.sh'))).toBe(true)
    expect(existsSync(`${profile}.bak-before-ghbot`)).toBe(true)
    const defined = spawnSync('bash', ['-c', `. "${profile}"; type ghbot`], { env, encoding: 'utf8' })
    expect(defined.stdout).toContain('ghbot is a function')

    expect(run('--uninstall').status).toBe(0)
    const removed = readFileSync(profile, 'utf8')
    expect(removed).toContain('export KEEP=1')
    expect(removed).not.toContain('ghbot')
    expect(existsSync(join(home, 'ghbot.sh'))).toBe(false)
  })

  it('refuses an unknown argument', () => {
    const result = spawnSync('bash', [setupSh, '--nope'], { encoding: 'utf8' })
    expect(result.status).toBe(2)
  })
})

describe.skipIf(!pwshAvailable)('setup-ghbot.ps1', () => {
  it('installs one block, keeps the rest of the profile, and uninstalls cleanly', () => {
    const root = temporaryRoot()
    const profile = join(root, 'profile.ps1')
    const home = join(root, 'home')
    writeFileSync(profile, '$env:KEEP = "1"\n')
    const env = { ...process.env, WOLFSTAR_GHBOT_HOME: home }
    const run = (...args: string[]) =>
      spawnSync(pwsh, ['-NoProfile', '-NonInteractive', '-File', setupPs1, '-ProfilePath', profile, ...args], {
        env,
        encoding: 'utf8',
      })

    expect(run().status).toBe(0)
    expect(run().status).toBe(0)
    const installed = readFileSync(profile, 'utf8')
    expect(installed.split(BEGIN)).toHaveLength(2)
    expect(installed).toContain('$env:KEEP = "1"')
    expect(existsSync(join(home, 'ghbot.ps1'))).toBe(true)
    expect(existsSync(`${profile}.bak-before-ghbot`)).toBe(true)
    const defined = spawnSync(
      pwsh,
      [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        `. '${profile.replaceAll("'", "''")}'; (Get-Command ghbot).CommandType`,
      ],
      { env, encoding: 'utf8' },
    )
    expect(defined.stdout.trim()).toBe('Function')

    expect(run('-Uninstall').status).toBe(0)
    const removed = readFileSync(profile, 'utf8')
    expect(removed).toContain('$env:KEEP = "1"')
    expect(removed).not.toContain('ghbot')
    expect(existsSync(join(home, 'ghbot.ps1'))).toBe(false)
  }, 60_000)
})
