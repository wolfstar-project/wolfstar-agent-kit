#Requires -Version 7.0
# Shared helpers for the PowerShell hooks, the twin of check-config.sh.
# Dot-source it from a hook: . "$PSScriptRoot/check-config.ps1"
#
# A hook reads one JSON object on stdin and answers with one JSON object on
# stdout. It never throws for a bad input; an unreadable input allows the call.

Set-StrictMode -Version 3.0

# The input Read-HookInput parsed last, so the hit log and the session helpers can read it.
$script:CurrentHookInput = $null

$script:HookUtf8 = [System.Text.UTF8Encoding]::new($false)
try { [Console]::OutputEncoding = $script:HookUtf8 }
catch [System.IO.IOException] { } # No console is attached, so there is no encoding to set.

# Reads the hook input. Returns $null when stdin is empty or not JSON.
function Read-HookInput {
  $reader = [System.IO.StreamReader]::new([Console]::OpenStandardInput(), $script:HookUtf8)
  try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
  if ([string]::IsNullOrWhiteSpace($text)) { return $null }
  try { $script:CurrentHookInput = ($text | ConvertFrom-Json -Depth 20) }
  catch [System.ArgumentException] { return $null }
  return $script:CurrentHookInput
}

# Reads a nested field as text. A missing field, a null, or a missing object
# reads as an empty string, the way jq -r '.a.b // empty' does.
function Get-HookField($Object, [string[]]$Path) {
  $current = $Object
  foreach ($name in $Path) {
    if ($null -eq $current) { return '' }
    $property = $current.PSObject.Properties[$name]
    if ($null -eq $property) { return '' }
    $current = $property.Value
  }
  if ($null -eq $current) { return '' }
  if ($current -is [string]) { return $current }
  return ($current | ConvertTo-Json -Compress -Depth 10)
}

# A project turns a hook off in .claude/hooks.json: {"disabled": ["name"]}.
function Test-HookDisabled([string]$Name) {
  $config = [System.IO.Path]::Combine((Get-Location).ProviderPath, '.claude', 'hooks.json')
  if (-not [System.IO.File]::Exists($config)) { return $false }
  try { $parsed = [System.IO.File]::ReadAllText($config) | ConvertFrom-Json -Depth 10 }
  catch [System.ArgumentException] { return $false } # A broken config disables nothing, as jq's failure does.
  $property = $parsed.PSObject.Properties['disabled']
  if ($null -eq $property -or $null -eq $property.Value) { return $false }
  return @($property.Value) -ccontains $Name
}

function Write-HookJson($Value) {
  [Console]::Out.Write(($Value | ConvertTo-Json -Compress -Depth 10) + "`n")
}

function Write-HookDeny([string]$Reason) {
  Write-HookJson ([ordered]@{
      hookSpecificOutput = [ordered]@{
        hookEventName            = 'PreToolUse'
        permissionDecision       = 'deny'
        permissionDecisionReason = $Reason
      }
    })
  Write-HookHit 'deny' $Reason $script:CurrentHookInput
}

function Write-HookRewrite([string]$Command, [string]$Reason) {
  Write-HookJson ([ordered]@{
      hookSpecificOutput = [ordered]@{
        hookEventName            = 'PreToolUse'
        permissionDecision       = 'allow'
        permissionDecisionReason = $Reason
        updatedInput             = [ordered]@{ command = $Command }
      }
    })
  Write-HookHit 'rewrite' $Reason $script:CurrentHookInput
}

# A PostToolUse or PostToolUseFailure hook answers with context the model reads.
function Write-HookFollowup([string]$Message, [string]$EventName = 'PostToolUse') {
  Write-HookJson ([ordered]@{
      hookSpecificOutput = [ordered]@{
        hookEventName     = $EventName
        additionalContext = $Message
      }
    })
}

# One temp file per session, so a PostToolUse hook suggests each fix once.
# Claude Code sends session_id on stdin. The opencode plugin sets CLAUDE_SESSION_ID.
function Get-HookSessionFile([string]$Prefix) {
  $session = Get-HookField $script:CurrentHookInput 'session_id'
  if ($session -eq '') { $session = if ($env:CLAUDE_SESSION_ID) { $env:CLAUDE_SESSION_ID } else { "$PID" } }
  return [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "$Prefix-$session")
}

function Test-HookSessionMark([string]$File, [string]$Text) {
  if (-not [System.IO.File]::Exists($File)) { return $false }
  return [System.IO.File]::ReadAllText($File).Contains($Text)
}

function Add-HookSessionMark([string]$File, [string]$Text) {
  [System.IO.File]::AppendAllText($File, "$Text`n")
}

# --- Hook hit log, the twin of hit-log.sh ---------------------------------
# Write-HookDeny and Write-HookRewrite call Write-HookHit. It lives here, not in a file of its own,
# because the Windows installer copies only the scripts a hook dot-sources itself.

# Returns the surface that ran this hook: claude, codex, opencode, antigravity, or unknown.
# Claude Code sets CLAUDE_PROJECT_DIR on hooks only. Codex user hooks inherit its process environment,
# so a stdin turn_id marks them.
function Get-HookSurface($HookInput) {
  if ($env:WOLFSTAR_AGENT_HOOK_SURFACE -cin 'claude', 'codex', 'opencode', 'antigravity') { return $env:WOLFSTAR_AGENT_HOOK_SURFACE }
  if ($env:CLAUDE_PROJECT_DIR) { return 'claude' }
  if ($env:PLUGIN_ROOT) { return 'codex' }
  if ($null -ne $HookInput -and $null -ne $HookInput.PSObject.Properties['turn_id']) { return 'codex' }
  return 'unknown'
}

# The file name of the hook that is running: the outermost script on the call stack.
function Get-HookScriptName {
  $frame = Get-PSCallStack | Where-Object { $_.ScriptName } | Select-Object -Last 1
  if ($null -eq $frame) { return 'unknown' }
  return [System.IO.Path]::GetFileName($frame.ScriptName)
}

# Succeeds once per hook and tool call, keyed on stdin session_id and tool_use_id. Creating the marker
# file fails when it exists, so one of two parallel runs wins. A call without both ids always logs.
function Test-FirstHookRun([string]$Directory, $HookInput) {
  $session = Get-HookField $HookInput 'session_id'
  $call = Get-HookField $HookInput 'tool_use_id'
  if ($session -eq '' -or $call -eq '') { return $true }
  $seen = [System.IO.Path]::Combine($Directory, 'hook-hits.seen')
  [System.IO.Directory]::CreateDirectory($seen) | Out-Null
  $limit = [DateTime]::UtcNow.AddMinutes(-1440)
  foreach ($entry in [System.IO.Directory]::GetFiles($seen)) {
    if ([System.IO.File]::GetLastWriteTimeUtc($entry) -lt $limit) { [System.IO.File]::Delete($entry) }
  }
  $name = ((Get-HookScriptName) + ".$session.$call") -replace '[^A-Za-z0-9._-]', '_'
  if ($name.Length -gt 200) { $name = $name.Substring(0, 200) }
  try {
    [System.IO.File]::Open([System.IO.Path]::Combine($seen, $name), 'CreateNew', 'Write').Dispose()
    return $true
  }
  catch [System.IO.IOException] { return $false }
}

# Appends one line to the hit log: Write-HookHit deny|rewrite <reason> <parsed stdin>.
# The line keeps an 80 character reason prefix and never the command.
# A failed write is ignorable, so it never changes the decision or the hook output.
function Write-HookHit([string]$Decision, [string]$Reason, $HookInput) {
  try {
    $stateHome = if ($env:XDG_STATE_HOME) { $env:XDG_STATE_HOME } else {
      [System.IO.Path]::Combine($(if ($env:HOME) { $env:HOME } else { $HOME }), '.local', 'state')
    }
    $directory = [System.IO.Path]::Combine($stateHome, 'wolfstar-agent-kit')
    [System.IO.Directory]::CreateDirectory($directory) | Out-Null
    if (-not (Test-FirstHookRun $directory $HookInput)) { return }
    $prefix = if ($Reason.Length -gt 80) { $Reason.Substring(0, 80) } else { $Reason }
    if ($prefix.Length -gt 0 -and [char]::IsHighSurrogate($prefix[$prefix.Length - 1]) -and $Reason.Length -gt 80) {
      $prefix = $prefix.Substring(0, $prefix.Length - 1)
    }
    $line = [ordered]@{
      time     = [DateTime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [System.Globalization.CultureInfo]::InvariantCulture)
      hook     = Get-HookScriptName
      decision = $Decision
      surface  = Get-HookSurface $HookInput
      reason   = $prefix
    }
    [System.IO.File]::AppendAllText(
      [System.IO.Path]::Combine($directory, 'hook-hits.jsonl'),
      (($line | ConvertTo-Json -Compress) + "`n"),
      [System.Text.UTF8Encoding]::new($false))
  }
  catch { } # A failed write is ignorable by design.
}
