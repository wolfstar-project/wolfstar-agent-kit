#Requires -Version 7.0
# ghbot: run gh as the wolfstarbot machine account, for wolfstar-project repositories only.
#
# Dot-source this file; scripts/setup-ghbot.ps1 does that from your profile.
# Each call reads the token from 1Password and gives it to that one gh command as
# GH_TOKEN, then restores the old value. Nothing is written to disk, and the
# active gh login is untouched. It refuses any owner other than wolfstar-project,
# and any repository it cannot name. scripts/ghbot.sh is the bash twin.
#
#   ghbot pr create ...            repository of the current directory
#   ghbot -R wolfstar-project/x pr view 1
#   ghbot whoami                   the login the token belongs to
#
# WOLFSTAR_GHBOT_OWNER, WOLFSTAR_GHBOT_OP_ITEM and WOLFSTAR_GHBOT_OP_FIELD rename
# the owner, the 1Password item and its field.

function ghbot {
  $owner = if ($env:WOLFSTAR_GHBOT_OWNER) { $env:WOLFSTAR_GHBOT_OWNER } else { 'wolfstar-project' }
  $item = if ($env:WOLFSTAR_GHBOT_OP_ITEM) { $env:WOLFSTAR_GHBOT_OP_ITEM } else { 'github-wolfstar-personal-token' }
  $field = if ($env:WOLFSTAR_GHBOT_OP_FIELD) { $env:WOLFSTAR_GHBOT_OP_FIELD } else { 'credenziale' }
  # PowerShell reads `--json number,title` as an array; gh wants the one string back.
  $passArgs = @(foreach ($argument in $args) { if ($argument -is [array]) { $argument -join ',' } else { $argument } })
  $whoami = ($passArgs.Count -eq 1 -and $passArgs[0] -eq 'whoami')

  if (-not $whoami) {
    $repo = $null
    for ($i = 0; $i -lt $passArgs.Count; $i++) {
      if ($passArgs[$i] -in '-R', '--repo' -and $i + 1 -lt $passArgs.Count) { $repo = $passArgs[$i + 1]; break }
      if ($passArgs[$i] -like '--repo=*') { $repo = $passArgs[$i].Substring(7); break }
    }
    if ($repo) {
      $target = ($repo -replace '^(https?://)?([^/]+\.[^/]+/)?', '').Split('/')[0]
    } else {
      $remote = git remote get-url origin 2>$null
      $target = if ($remote -match '[:/]([^/:]+)/[^/]+?(\.git)?$') { $Matches[1] } else { $null }
    }
    if ($target -ne $owner) {
      Write-Error "ghbot: only $owner repositories (this one: '$target'). Use gh for anything else."
      $global:LASTEXITCODE = 1
      return
    }
  }

  $raw = op item get $item --fields "label=$field" --reveal 2>$null
  if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($raw)) {
    Write-Error 'ghbot: could not read the token from 1Password (is it unlocked?)'
    $global:LASTEXITCODE = 1
    return
  }
  $previous = $env:GH_TOKEN
  $env:GH_TOKEN = $raw.Trim()
  try {
    if ($whoami) { gh api user --jq .login } else { gh @passArgs }
  } finally {
    $env:GH_TOKEN = $previous
    Remove-Variable raw -ErrorAction SilentlyContinue
  }
}
