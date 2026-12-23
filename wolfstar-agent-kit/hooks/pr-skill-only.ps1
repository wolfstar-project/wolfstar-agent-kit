#Requires -Version 7.0
# Require the PR skill and a valid PR body for pull request creation and description changes.
# The twin of pr-skill-only.sh.
. "$PSScriptRoot/check-config.ps1"
. "$PSScriptRoot/command-text.ps1"
if (Test-HookDisabled 'pr-skill-only') { exit 0 }

$hookInput = Read-HookInput
$command = Get-HookField $hookInput 'tool_input', 'command'
if ($command -eq '') { $command = Get-HookField $hookInput 'tool_input', 'cmd' }
$cwd = Get-HookField $hookInput 'cwd'
if ($command -eq '') { exit 0 }

function Deny([string]$Reason) {
  Write-HookDeny $Reason
  exit 0
}

# A multi-line call puts gh on its own line, so the text is normalized first.
$code = ConvertTo-CommandCode $command

$commandStart = '(^\s*|[|&;(`]\s*)'
# An inline assignment or an env or timeout wrapper keeps gh at the command
# position, so the patterns must see through a leading prefix of them.
$leadItem = '[A-Za-z_][A-Za-z0-9_]*=\S*|env|timeout(\s+\S+)?'
$lead = "((${leadItem})\s+)*"
# The allow patterns accept other inline assignments (such as
# WOLFSTAR_AGENT_GITHUB_PRIVATE=owner/repo) and wrappers around
# WOLFSTAR_AGENT_PR_SKILL=1, while rejecting a later override to another value.
$skillLead = "${lead}WOLFSTAR_AGENT_PR_SKILL=1\s+${lead}"
# ghbot forwards to gh as wolfstarbot, so it takes the same rule. A repository
# selector may sit between the executable and its subcommand.
$cli = 'gh(bot)?\s+((--repo|-R)\s+\S+\s+|--repo=\S+\s+)*'
$skillOverride = 'WOLFSTAR_AGENT_PR_SKILL=1\s.*WOLFSTAR_AGENT_PR_SKILL=([^1\s]|1\S|$|\s)'
$bodyFlag = '(--body-file|--body|-b|-F)(=|\s|$)'
$prCreate = "${commandStart}${lead}${cli}pr\s+create(\s|$)"
$prBodyEdit = "${commandStart}${lead}${cli}pr\s+edit\s[^|&;]*${bodyFlag}"
$skillCreate = "${commandStart}${skillLead}${cli}pr\s+create(\s|$)"
$skillBodyEdit = "${commandStart}${skillLead}${cli}pr\s+edit\s[^|&;]*${bodyFlag}"

$isSkillCall = $false
$isCreate = $false
$createMatch = [regex]::Match($code, $skillCreate)
$editMatch = [regex]::Match($code, $skillBodyEdit)
if ($createMatch.Success) {
  if ($createMatch.Value -cnotmatch $skillOverride) {
    $isSkillCall = $true
    $isCreate = $true
  }
}
elseif ($editMatch.Success) {
  if ($editMatch.Value -cnotmatch $skillOverride) { $isSkillCall = $true }
}

if (-not $isSkillCall) {
  if ($code -cmatch $prCreate -or $code -cmatch $prBodyEdit) {
    Deny 'Use the Wolfstar Agent Kit PR skill: `wolfstar-agent-kit:pr`. Claude Code invokes it as `/wolfstar-agent-kit:pr`. Codex invokes it as `$wolfstar-agent-kit:pr`. Antigravity loads the `pr` skill. It loads the repository template and required disclosure.'
  }
  exit 0
}

function Resolve-HomePath([string]$Path) {
  if ($Path -eq '~' -or $Path.StartsWith('~/') -or $Path.StartsWith('~\')) {
    return $HOME + $Path.Substring(1)
  }
  return $Path
}

# Resolve the target directory from an explicit `cd` in the command or hook cwd.
$baseDir = if ($cwd -ne '') { $cwd } else { (Get-Location).Path }
$targetDir = $baseDir
$cdPattern = '(^|[|&;(])\s*cd\s+([^\s|&;)]+)'
$ghSegment = ''
foreach ($segment in ($code -split '[;|&]')) {
  if ($segment -cmatch $skillCreate -or $segment -cmatch $skillBodyEdit) {
    $ghSegment = $segment
    break
  }
  $cdMatch = [regex]::Match($segment, $cdPattern)
  if ($cdMatch.Success) {
    $candidate = $cdMatch.Groups[2].Value
    if ($candidate -ne '-') {
      $candidate = Resolve-HomePath $candidate
      $targetDir = if ([System.IO.Path]::IsPathRooted($candidate)) { $candidate } else { "$targetDir/$candidate" }
    }
  }
}

# Also inspect quoted `cd "..."` if the unquoted scan left targetDir unchanged.
$quotedCdMatch = [regex]::Match($command, '(^|[|&;(\n])\s*cd\s+[''"]([^''"\n]+)[''"]')
if ($targetDir -ceq $baseDir -and $quotedCdMatch.Success) {
  $candidate = Resolve-HomePath $quotedCdMatch.Groups[2].Value
  $targetDir = if ([System.IO.Path]::IsPathRooted($candidate)) { $candidate } else { "$baseDir/$candidate" }
}

# Require an explicit body on creation; --fill and empty bodies skip the template.
if ($isCreate -and $ghSegment -cnotmatch "\s${bodyFlag}") {
  Deny 'Pass --body or --body-file formatted with the Wolfstar Agent Kit PR skill instead of --fill or an empty body.'
}

# Extract body text from --body-file / -F when it points to an existing file not written in this command.
$bodyText = $command
$bodyFileMatch = [regex]::Match($command, '(--body-file|-F)(=|\s+)[''"]?([^''"\s|&;)]+)[''"]?')
$catFileMatch = [regex]::Match($command, '\$\(cat\s+[''"]?([^''"\s|&;)]+)[''"]?\s*\)')
if ($ghSegment -cmatch '\s(--body-file|-F)(=|\s|$)') {
  $bodyFile = if ($bodyFileMatch.Success) { $bodyFileMatch.Groups[3].Value } else { '' }
  if ($bodyFile -ne '' -and $bodyFile -ne '-' -and -not $command.Contains('<<')) {
    $bodyFile = Resolve-HomePath $bodyFile
    $resolvedFile = $bodyFile
    if (-not [System.IO.Path]::IsPathRooted($bodyFile)) {
      if (Test-Path -LiteralPath "$targetDir/$bodyFile" -PathType Leaf) { $resolvedFile = "$targetDir/$bodyFile" }
      elseif (Test-Path -LiteralPath "$baseDir/$bodyFile" -PathType Leaf) { $resolvedFile = "$baseDir/$bodyFile" }
    }
    if (Test-Path -LiteralPath $resolvedFile -PathType Leaf) { $bodyText = Get-Content -LiteralPath $resolvedFile -Raw }
  }
}
elseif (-not $command.Contains('<<') -and $catFileMatch.Success) {
  $catFile = Resolve-HomePath $catFileMatch.Groups[1].Value
  if (-not [System.IO.Path]::IsPathRooted($catFile) -and (Test-Path -LiteralPath "$targetDir/$catFile" -PathType Leaf)) {
    $catFile = "$targetDir/$catFile"
  }
  if (Test-Path -LiteralPath $catFile -PathType Leaf) { $bodyText = Get-Content -LiteralPath $catFile -Raw }
}

$disclosure = '> 🤖 AI disclosure: [Wolfstar Agent Kit](https://github.com/wolfstar-project/wolfstar-agent-kit) modified this description. [AI open source policy](https://redstar071.dev/blog/ai-in-open-source).'
if (-not $bodyText.Contains($disclosure)) {
  Deny 'PR body is missing the required AI disclosure. Re-read the Wolfstar Agent Kit PR skill (`pr`) and use the repository PR template with the exact disclosure line.'
}

# Strip fenced code blocks before checking headings so markdown examples do not false-positive.
$inFence = $false
$bodyLines = [System.Collections.Generic.List[string]]::new()
foreach ($line in ($bodyText -split "\r?\n")) {
  if ($line -cmatch '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
  if (-not $inFence) { $bodyLines.Add($line) }
}

foreach ($line in $bodyLines) {
  if ($line -match '^\s*#{1,6}\s+(verification|test\s+plan|testing|qa)\s*:?\s*$') {
    Deny 'Omit verification, testing, and QA sections from the PR description. Follow the Wolfstar Agent Kit PR skill verification comment rule instead.'
  }
}

# Enforce the Wolfstar PR template headings when the repository uses that template.
$requireWolfstarTemplate = $false
$explicitRepo = ''
$segmentRepo = [regex]::Match($ghSegment, '\s(--repo|-R)(=|\s+)([^\s|&;)]+)')
$commandRepo = [regex]::Match($command, '\s(--repo|-R)(=|\s+)[''"]?([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)[''"]?')
if ($segmentRepo.Success) { $explicitRepo = $segmentRepo.Groups[3].Value }
elseif ($commandRepo.Success) { $explicitRepo = $commandRepo.Groups[3].Value }

$repoRoot = ''
if (Test-Path -LiteralPath $targetDir -PathType Container) {
  $top = & git -C $targetDir rev-parse --show-toplevel 2>$null
  if ($LASTEXITCODE -eq 0 -and $top) { $repoRoot = "$top".Trim() }
}

$localTemplate = ''
if ($repoRoot -ne '') {
  foreach ($candidate in @(
      '.github/PULL_REQUEST_TEMPLATE.md', '.github/pull_request_template.md',
      'docs/PULL_REQUEST_TEMPLATE.md', 'docs/pull_request_template.md')) {
    if (Test-Path -LiteralPath "$repoRoot/$candidate" -PathType Leaf) {
      $localTemplate = "$repoRoot/$candidate"
      break
    }
  }
}

if ($localTemplate -ne '') {
  $template = Get-Content -LiteralPath $localTemplate -Raw
  if ($template.Contains('### ❓ Type of change') -and $template.Contains('### 📚 Description')) {
    $requireWolfstarTemplate = $true
  }
}
else {
  $remoteSlug = $explicitRepo
  if ($remoteSlug -eq '' -and $repoRoot -ne '') {
    $origin = & git -C $repoRoot remote get-url origin 2>$null
    if ($LASTEXITCODE -eq 0 -and $origin) { $remoteSlug = "$origin".Trim() }
  }
  if ($remoteSlug -match '(github\.com[:/]|^)wolfstar-project/') { $requireWolfstarTemplate = $true }
}

if ($requireWolfstarTemplate) {
  $bodyNoFences = $bodyLines -join "`n"
  if (-not $bodyNoFences.Contains('### ❓ Type of change') -or -not $bodyNoFences.Contains('### 📚 Description')) {
    Deny 'PR body does not match the repository template (`### ❓ Type of change` and `### 📚 Description`). Re-read the Wolfstar Agent Kit PR skill (`pr`) and fill the template.'
  }
}

exit 0
