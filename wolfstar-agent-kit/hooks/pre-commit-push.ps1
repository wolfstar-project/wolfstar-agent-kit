#Requires -Version 7.0
# PreToolUse (Bash): run `check` before a commit, push, or pull request, and deny on failure.
# Tests are skipped: a full suite can outlast the hook timeout, and a timeout allows the call. CI runs them.
. "$PSScriptRoot/check-config.ps1"
. "$PSScriptRoot/command-text.ps1"

$hookInput = Read-HookInput
$command = Get-HookField $hookInput 'tool_input', 'command'
if ($command -eq '') { $command = Get-HookField $hookInput 'tool_input', 'cmd' }
if ($command -eq '') { exit 0 }

$lead = '((([A-Za-z_][A-Za-z0-9_]*=\S*)|env|command|timeout\s+\S+)\s+)*'
$gated = "^\s*${lead}(git(\s+-C\s+(?<dir>\S+))?\s+(?<verb>commit|push)|gh(bot)?\s+pr\s+create)(\s|`$)"

# Returns $Path as seen from directory $Base.
function Resolve-GatePath([string]$Base, [string]$Path) {
  $expanded = $Path -replace '^~', $HOME
  if ([System.IO.Path]::IsPathRooted($expanded)) { return $expanded }
  return "$Base/$expanded"
}

# Walk the command in order, so a `cd` before the call moves the checked directory.
$target = Get-HookField $hookInput 'cwd'
if ($target -eq '') { $target = (Get-Location).ProviderPath }
$verb = ''
foreach ($segment in (ConvertTo-CommandCode $command -QuotedTokens) -split '[;|&()]') {
  if ($segment -cmatch '^\s*cd\s+(\S+)\s*$') {
    $target = Resolve-GatePath $target $Matches[1]
  }
  elseif ($segment -cmatch $gated) {
    if ($Matches.ContainsKey('dir')) { $target = Resolve-GatePath $target $Matches['dir'] }
    $verb = if ($Matches.ContainsKey('verb')) { $Matches['verb'] } else { 'pr' }
    break
  }
}
if ($verb -eq '') { exit 0 }

# A directory that does not exist fails in the shell, so there is nothing to check.
if (-not (Test-Path -LiteralPath $target -PathType Container)) { exit 0 }
$root = & git -C $target rev-parse --show-toplevel 2>$null
if ($LASTEXITCODE -ne 0 -or -not $root) { $root = $target }
Set-Location -LiteralPath $root
if (Test-HookDisabled 'pre-commit-push') { exit 0 }

$context = ''
if ($verb -ceq 'commit') {
  $context = 'Commit format: type(scope): description. Types: feat/fix/docs/refactor/test/chore. Scope: monorepo folder or treeshakable export name, omit if neither applies. Subject under 70 chars.'
}

$check = Get-Command check -CommandType Application, ExternalScript -ErrorAction Ignore | Select-Object -First 1
if ($null -eq $check) {
  $context = ("$context " + '`check` is not on PATH, so nothing ran. Install: ln -sf <wolfstar-agent-kit>/bin/check ~/.local/bin/check').TrimStart()
}
else {
  $skip = ''
  if (Test-HookDisabled 'oxlint') { $skip += 'oxlint,' }
  if (Test-HookDisabled 'oxfmt') { $skip += 'oxfmt,' }
  if (Test-HookDisabled 'typecheck') { $skip += 'typecheck,' }
  $env:CHECK_SKIP = "${skip}test,"
  $output = ($null | & $check.Source 2>&1 | Out-String).TrimEnd()
  if ($LASTEXITCODE -ne 0) {
    if ($output.Length -gt 4000) { $output = $output.Substring($output.Length - 4000) }
    Write-HookDeny "``check`` failed in $root. Fix every failure, then retry.`n$output"
    exit 0
  }
}

if ($context -ne '') {
  Write-HookJson ([ordered]@{
      hookSpecificOutput = [ordered]@{
        hookEventName     = 'PreToolUse'
        additionalContext = $context
      }
    })
}
exit 0
