#Requires -Version 7.0
# Send GitHub writes on wolfstar-project repositories through ghbot. The twin of ghbot-routing.sh.
# ghbot runs gh as wolfstarbot. Plain gh runs as the owner's personal account.
. "$PSScriptRoot/check-config.ps1"
. "$PSScriptRoot/command-text.ps1"
if (Test-HookDisabled 'ghbot-routing') { exit 0 }

$hook = Read-HookInput
$command = Get-HookField $hook 'tool_input', 'command'
if ($command -eq '') { $command = Get-HookField $hook 'tool_input', 'cmd' }
if ($command -eq '') { exit 0 }
$code = ConvertTo-CommandCode $command -QuotedTokens

$owner = if ($env:WOLFSTAR_GHBOT_OWNER) { $env:WOLFSTAR_GHBOT_OWNER } else { 'wolfstar-project' }
$directory = Get-HookField $hook 'cwd'
if ($directory -eq '') { $directory = (Get-Location).ProviderPath }

$reason = "Use ghbot for GitHub writes on $owner repositories. ghbot runs gh as wolfstarbot. Example: WOLFSTAR_AGENT_PR_SKILL=1 ghbot pr create. If ghbot fails, stop and report it. Never fall back to your own gh login."

function Write-GhbotDeny { Write-HookDeny $script:reason; exit 0 }

# Returns the owner of a repository selector: owner/repo, a github.com URL, or a Git remote URL.
function Get-SelectorOwner([string]$Value) {
  if ($Value.EndsWith('.git', [StringComparison]::Ordinal)) { $Value = $Value.Substring(0, $Value.Length - 4) }
  $Value = $Value.TrimEnd('/')
  $found = [regex]::Match($Value, '^(.*[:/])?(?<owner>[^/:\s]+)/[^/:\s]+$')
  if ($found.Success) { return $found.Groups['owner'].Value }
  return ''
}

# Returns the owner of the origin remote of a directory, or nothing outside a checkout.
function Get-RemoteOwner([string]$Path) {
  if (-not [System.IO.Directory]::Exists($Path)) { return '' }
  $remote = (& git -C $Path remote get-url origin 2>$null)
  if ($LASTEXITCODE -ne 0 -or -not $remote) { return '' }
  return Get-SelectorOwner ([string]$remote).Trim()
}

function Test-Owner([string]$Value) { return $Value -ne '' -and $Value -ieq $script:owner }

$leadItem = '[A-Za-z_][A-Za-z0-9_]*=\S*|env(\s+(-u\s+[A-Za-z_][A-Za-z0-9_]*|--unset=\S+|-i|--ignore-environment))*|timeout(\s+\S+)?|bash\s+-c|sh\s+-c|command|exec|do|then|else|!'
$lead = "((${leadItem})\s+)*"
$globalRepo = '((--repo|-R)\s+\S+\s+|--repo=\S+\s+)*'
# Windows installs gh.exe, and its path may use backslashes.
$ghCall = '^[\s(`]*' + $lead + '(\S*[/\\])?gh(\.exe)?\s+' + $globalRepo + '(?<family>api|pr|issue|label|release|run|workflow)\s+(?<action>\S+)'
$changeDirectory = '^[\s(]*cd\s+(?<target>\S+)\s*$'

$writeCommands = @(
  'pr create', 'pr edit', 'pr comment', 'pr review', 'pr merge', 'pr close', 'pr reopen',
  'pr ready', 'pr lock', 'pr unlock', 'pr update-branch',
  'issue create', 'issue edit', 'issue comment', 'issue close', 'issue reopen', 'issue delete',
  'issue transfer', 'issue pin', 'issue unpin', 'issue lock', 'issue unlock', 'issue develop',
  'label create', 'label edit', 'label delete', 'label clone',
  'release create', 'release edit', 'release delete', 'release upload', 'release delete-asset',
  'run rerun', 'run cancel', 'run delete',
  'workflow run', 'workflow enable', 'workflow disable'
)
$valueOptions = @(
  '-X', '--method', '-H', '--header', '-f', '-F', '--field', '--raw-field', '--input', '-q', '--jq',
  '-t', '--template', '-p', '--preview', '--hostname', '--cache'
)

foreach ($call in ($code -split '[;|&]')) {
  # A cd earlier in the same command moves the checkout that gh reads.
  $cd = [regex]::Match($call, $changeDirectory)
  if ($cd.Success) {
    $target = $cd.Groups['target'].Value
    if ($target -ceq '~' -or $target.StartsWith('~/', [StringComparison]::Ordinal)) { $target = $HOME + $target.Substring(1) }
    if (-not [System.IO.Path]::IsPathRooted($target)) { $target = "$directory/$target" }
    $directory = $target
    continue
  }
  $matched = [regex]::Match($call, $ghCall)
  if (-not $matched.Success) { continue }
  $invocation = $matched.Value
  $family = $matched.Groups['family'].Value
  $action = $matched.Groups['action'].Value

  if ($family -ceq 'api') {
    # A field flag makes gh send POST unless the method is set.
    $methodMatch = [regex]::Match($call, '\s(-X\s*|--method(=|\s+))(?<method>[A-Za-z]+)(\s|$)')
    if ($methodMatch.Success) { $method = $methodMatch.Groups['method'].Value.ToUpperInvariant() }
    elseif ($call -cmatch '\s(-f|-F|--field|--raw-field|--input)(=|\s|$)') { $method = 'POST' }
    else { $method = 'GET' }
    if ($method -ceq 'GET' -or $method -ceq 'HEAD') { continue }
    # The endpoint is the first word after api that is no option and no option value.
    $path = ''
    $skip = $false
    $rest = [regex]::Match($call, '\sapi\s(?<rest>.*)$').Groups['rest'].Value
    foreach ($word in ($rest -split '\s+' | Where-Object { $_ -ne '' })) {
      if ($skip) { $skip = $false; continue }
      if ($valueOptions -ccontains $word) { $skip = $true }
      elseif ($word.StartsWith('-', [StringComparison]::Ordinal)) { }
      else { $path = $word; break }
    }
    $path = $path.TrimStart('/')
    if ($path.StartsWith('repos/{owner}/', [StringComparison]::Ordinal) -or $path.StartsWith('repos/:owner/', [StringComparison]::Ordinal)) { }
    elseif ($path -cmatch '^repos/[^/]+/') {
      if (Test-Owner $path.Split('/')[1]) { Write-GhbotDeny }
      continue
    }
    elseif ($path -cmatch '^orgs/.') {
      if (Test-Owner $path.Split('/')[1]) { Write-GhbotDeny }
      continue
    }
    else { continue }
  }
  elseif ($writeCommands -cnotcontains "$family $action") { continue }

  # An explicit selector names the repository. Without one, gh reads GH_REPO, then origin.
  $selected = ''
  $words = @($call -split '\s+' | Where-Object { $_ -ne '' })
  for ($index = 0; $index -lt $words.Count; $index++) {
    $word = $words[$index]
    if ($word -ceq '--repo' -or $word -ceq '-R') {
      $selected = if ($index + 1 -lt $words.Count) { $words[$index + 1] } else { '' }
    }
    elseif ($word.StartsWith('--repo=', [StringComparison]::Ordinal)) { $selected = $word.Substring(7) }
  }
  if ($selected -eq '') {
    $inline = [regex]::Match($invocation, '(^|\s)GH_REPO=(?<repo>\S+)')
    if ($inline.Success) { $selected = $inline.Groups['repo'].Value }
  }
  if ($selected -ne '') {
    if (Test-Owner (Get-SelectorOwner $selected)) { Write-GhbotDeny }
  }
  elseif (Test-Owner (Get-RemoteOwner $directory)) { Write-GhbotDeny }
}
exit 0
