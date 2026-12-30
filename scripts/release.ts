import { execFileSync } from 'node:child_process'
import { readFileSync, writeFileSync } from 'node:fs'
import { glob } from 'node:fs/promises'
import process from 'node:process'

const dryRun = process.argv.includes('--dry-run')
const bumpType = process.argv[2] as 'patch' | 'minor' | 'major' | undefined

if (!bumpType || !['patch', 'minor', 'major'].includes(bumpType)) {
  console.error('Usage: pnpm release <patch|minor|major> [--dry-run]')
  process.exit(1)
}

function bumpVersion(version: string, type: 'patch' | 'minor' | 'major'): string {
  const [major, minor, patch] = version.split('.').map(Number)
  if (type === 'major') return `${major + 1}.0.0`
  if (type === 'minor') return `${major}.${minor + 1}.0`
  return `${major}.${minor}.${patch + 1}`
}

// Every manifest carries the same version. plugin.json is the source.
const pluginPath = 'wolfstar-agent-kit/.claude-plugin/plugin.json'
const manifestPaths = [
  pluginPath,
  'wolfstar-agent-kit/.codex-plugin/plugin.json',
  'wolfstar-agent-kit/.claude-plugin/plugin.windows.json',
  'wolfstar-agent-kit/plugins/antigravity/plugin.json',
  '.claude-plugin/marketplace.json',
]
const oldVersion = JSON.parse(readFileSync(pluginPath, 'utf-8')).version
const newVersion = bumpVersion(oldVersion, bumpType)

// A release is its squash-merged commit on main, so no tag marks it.
const git = (...args: string[]) => execFileSync('git', args, { encoding: 'utf8' }).trimEnd()
const releaseSubject = /^chore: release (v\d+\.\d+\.\d+)(?: \(#\d+\))?$/
const previous = git('log', '--format=%H%x09%s')
  .split('\n')
  .map((line) => line.split('\t'))
  .map(([hash, subject]) => ({ hash, version: releaseSubject.exec(subject)?.[1] }))
  .find((commit) => commit.version)
const range = previous ? `${previous.hash.slice(0, 8)}..HEAD` : 'HEAD'
const fields = git('log', '--reverse', '-z', '--format=%h%x00%s%x00%b', range, '--').split('\0')
const groups = new Map<string, string[]>([
  ['breaking change', []],
  ['feat', []],
  ['fix', []],
  ['chore', []],
])

for (let i = 0; i + 2 < fields.length; i += 3) {
  const [hash, subject, body] = fields.slice(i, i + 3)
  const conventional = subject.match(/^([a-z]+)(?:\([^()]+\))?(!)?: .+/i)
  const breaking = body.match(/^BREAKING[ -]CHANGE: .*/m)
  const type = conventional?.[2] || breaking ? 'breaking change' : (conventional?.[1].toLowerCase() ?? 'other')
  const entries = groups.get(type) ?? []
  entries.push(`  • ${subject} (${hash})${breaking ? `\n    ${breaking[0]}` : ''}`)
  groups.set(type, entries)
}

const changelog: string[] = []
for (const [type, entries] of groups) {
  if (entries.length) changelog.push(`${type} (${entries.length})\n${entries.join('\n')}`)
}

console.log(`\nRelease ${previous?.version ?? '(no previous release)'} → v${newVersion}`)
console.log(`Commits: ${range}`)
for (const group of changelog) console.log(`\n${group}`)
if (!fields[0]) console.log(previous ? `\nNo commits since ${previous.version}.` : '\nNo commits.')

const uncommitted = git('status', '--short')
if (uncommitted) console.log(`\nUncommitted files:\n${uncommitted}`)

if (dryRun) {
  console.log('\nDry run complete. No files, commits, or tags changed.')
  process.exit(0)
}

function refuse(reason: string): never {
  console.error(`\n${reason}`)
  process.exit(1)
}

// main only changes through a pull request.
const branch = git('branch', '--show-current')
if (!branch || branch === 'main')
  refuse('Release from its own branch. Run `wt switch --create chore/release --base origin/main` first.')
if (uncommitted) refuse(`Commit or remove these files first:\n${uncommitted}`)

console.log(`\nBumping ${oldVersion} → ${newVersion}`)

// Replace the version in place, so each file keeps its formatting.
for (const path of manifestPaths) {
  const content = readFileSync(path, 'utf-8')
  writeFileSync(path, content.replace(/("version":\s*")[^"]*"/, `$1${newVersion}"`))
  console.log(`  ✓ ${path}`)
}

// Update all SKILL.md files (if they have version in frontmatter)
for await (const file of glob('**/skill.md', { nocase: true })) {
  const content = readFileSync(file, 'utf-8')
  const updated = content.replace(/^(---[\s\S]*?version:\s*)[\d.]+/m, `$1${newVersion}`)
  if (updated !== content) {
    writeFileSync(file, updated)
    console.log(`  ✓ ${file}`)
  }
}

// Git operations. A failure here throws, and the steps already done stay.
const title = `chore: release v${newVersion}`
git('commit', '--all', '--quiet', '-m', title)
execFileSync('git', ['push', '--set-upstream', 'origin', 'HEAD'], { stdio: 'inherit' })
// The code block keeps GitHub from notifying an @name in a commit subject.
const body = `Releases v${newVersion}. Merging this pull request publishes it.\n\n\`\`\`\n${changelog.join('\n\n')}\n\`\`\``
// ghbot, never gh: it writes to wolfstar-project repositories as wolfstarbot.
execFileSync('ghbot', ['pr', 'create', '--base', 'main', '--head', branch, '--title', title, '--body', body], {
  stdio: 'inherit',
})

console.log(`\nOpened the pull request for v${newVersion}`)
