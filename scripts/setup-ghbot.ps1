#Requires -Version 7.0
<#
.SYNOPSIS
  Installs ghbot (scripts/ghbot.ps1) for PowerShell 7.
.DESCRIPTION
  Copies ghbot.ps1 to ~/.local/share/wolfstar-agent-kit and dot-sources it from
  a marked block in the profile. Running it again replaces the block, so it is
  safe to repeat. scripts/setup-ghbot.sh does the same for bash and WSL.
.PARAMETER ProfilePath
  The profile to edit. Defaults to the current user's profile for this host.
.PARAMETER Auth
  Credential source: gh for an isolated GitHub CLI profile, or 1password.
.PARAMETER Uninstall
  Remove the block and the installed copy.
.NOTES
  WOLFSTAR_GHBOT_HOME moves the install directory.
#>
param(
  [string]$ProfilePath = $PROFILE.CurrentUserCurrentHost,
  [ValidateSet('gh', '1password')][string]$Auth,
  [switch]$Uninstall
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$begin = '# >>> wolfstar-agent-kit ghbot >>>'
$end = '# <<< wolfstar-agent-kit ghbot <<<'
$destDir = if ($env:WOLFSTAR_GHBOT_HOME) { $env:WOLFSTAR_GHBOT_HOME } else { Join-Path $HOME '.local/share/wolfstar-agent-kit' }
$pattern = '(?s)\r?\n?' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end) + '\r?\n?'

$current = if (Test-Path -LiteralPath $ProfilePath) { Get-Content -LiteralPath $ProfilePath -Raw } else { '' }
if ($null -eq $current) { $current = '' }
$stripped = [regex]::Replace($current, $pattern, "`n")

if ($Uninstall) {
  if (Test-Path -LiteralPath $ProfilePath) { Set-Content -LiteralPath $ProfilePath -Value $stripped.TrimEnd() -Encoding utf8 }
  Remove-Item -LiteralPath (Join-Path $destDir 'ghbot.ps1') -Force -ErrorAction SilentlyContinue
  Write-Host "ghbot removed from $ProfilePath"
  return
}

if ($Auth) {
  $Auth = $Auth.ToLowerInvariant()
} else {
  $Auth = '1password'
  $managed = [regex]::Match($current, $pattern).Value
  if ($managed -match 'WOLFSTAR_GHBOT_AUTH = ''(gh|1password)''') { $Auth = $Matches[1] }
  $nonInteractive = [Environment]::GetCommandLineArgs() -match '^-(?:noni|noninteractive)$'
  if (-not $nonInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {
    $choice = Read-Host "GitHub login: gh (without 1Password) or 1password [$Auth]"
    if ($choice) { $Auth = $choice.ToLowerInvariant() }
    if ($Auth -cnotin 'gh', '1password') { throw 'Choose gh or 1password.' }
  }
}

New-Item -ItemType Directory -Force -Path $destDir, (Split-Path -Parent $ProfilePath) | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'ghbot.ps1') -Destination (Join-Path $destDir 'ghbot.ps1') -Force
if ((Test-Path -LiteralPath $ProfilePath) -and -not (Test-Path -LiteralPath "$ProfilePath.bak-before-ghbot")) {
  Copy-Item -LiteralPath $ProfilePath -Destination "$ProfilePath.bak-before-ghbot"
}
$installed = (Join-Path $destDir 'ghbot.ps1').Replace("'", "''")
$block = "$begin`n`$env:WOLFSTAR_GHBOT_AUTH = '$Auth'`n. '$installed'`n$end"
Set-Content -LiteralPath $ProfilePath -Value ($stripped.TrimEnd() + "`n`n" + $block) -Encoding utf8
if ($Auth -eq 'gh') {
  Write-Host "ghbot installed in $ProfilePath (open a new shell, run ghbot login as wolfstarbot, then ghbot whoami)"
} else {
  Write-Host "ghbot installed in $ProfilePath (open a new shell, then run: ghbot whoami)"
}
