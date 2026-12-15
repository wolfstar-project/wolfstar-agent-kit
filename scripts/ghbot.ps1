#Requires -Version 7.0
# ghbot: run gh as the wolfstarbot machine account, for wolfstar-project repositories only.
#
# Dot-source this file; scripts/setup-ghbot.ps1 does that from your profile.
# Uses 1Password or an isolated GitHub CLI profile. The active gh login is untouched.
# scripts/ghbot.sh is the Bash twin.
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

  $isLogin = ($passArgs.Count -eq 1 -and $passArgs[0] -eq 'login')
  $auth = if ($env:WOLFSTAR_GHBOT_AUTH) { $env:WOLFSTAR_GHBOT_AUTH } else { '1password' }
  if ($auth -cnotin '1password', 'gh') {
    [Console]::Error.WriteLine('ghbot: WOLFSTAR_GHBOT_AUTH must be 1password or gh')
    $global:LASTEXITCODE = 2
    return
  }

  $repo = $null
  if (-not $whoami -and -not $isLogin) {
    for ($i = 0; $i -lt $passArgs.Count; $i++) {
      $arg = $passArgs[$i]
      if ($arg -ceq '--') { break }
      if ($arg -clike '--hostname*' -or ($arg -clike '-R?*')) {
        [Console]::Error.WriteLine('ghbot: only github.com is supported; use -R OWNER/REPO')
        $global:LASTEXITCODE = 2
        return
      }
      if ($arg -cin '-R', '--repo' -or $arg -clike '--repo=*') {
        if ($null -ne $repo) {
          [Console]::Error.WriteLine('ghbot: specify the repository only once')
          $global:LASTEXITCODE = 2
          return
        }
        $repo = if ($arg -clike '--repo=*') { $arg.Substring(7) } elseif (++$i -lt $passArgs.Count) { $passArgs[$i] }
        if ([string]::IsNullOrWhiteSpace($repo)) { $global:LASTEXITCODE = 2; return }
      }
    }
    if ($null -eq $repo -and $env:GH_REPO) { $repo = $env:GH_REPO }
    if ($null -ne $repo) {
      $repo = $repo -creplace '^(https://)?github\.com/', ''
    } else {
      $remote = git remote get-url origin 2>$null
      $repo = if ($remote -match '[:/]([^/:]+/[^/]+)$') { $Matches[1] -replace '\.git$', '' }
    }
    $target = if ($repo -match '^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$') { $repo.Split('/')[0] }
    if ($target -cne $owner) {
      [Console]::Error.WriteLine("ghbot: only $owner repositories (this one: '$target'). Use gh for anything else.")
      $global:LASTEXITCODE = 1
      return
    }
  }

  # Restore the caller's environment even if a command fails.
  $saved = @{}
  foreach ($name in 'GH_CONFIG_DIR', 'GH_HOST', 'GH_REPO', 'GH_TOKEN', 'GITHUB_TOKEN', 'GH_ENTERPRISE_TOKEN', 'GITHUB_ENTERPRISE_TOKEN') {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
  }
  $PSNativeCommandUseErrorActionPreference = $false
  try {
    foreach ($name in 'GH_REPO', 'GH_TOKEN', 'GITHUB_TOKEN', 'GH_ENTERPRISE_TOKEN', 'GITHUB_ENTERPRISE_TOKEN') {
      [Environment]::SetEnvironmentVariable($name, $null, 'Process')
    }
    $config = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { Join-Path $HOME '.config' }
    $env:GH_CONFIG_DIR = if ($env:WOLFSTAR_GHBOT_CONFIG_DIR) { $env:WOLFSTAR_GHBOT_CONFIG_DIR } else { Join-Path $config 'wolfstar-ghbot' }
    $env:GH_HOST = 'github.com'

    if ($isLogin) {
      if ($auth -cne 'gh') {
        [Console]::Error.WriteLine('ghbot: login is only needed in GitHub CLI mode')
        $global:LASTEXITCODE = 2
        return
      }
      gh auth login --hostname github.com --web --git-protocol ssh --skip-ssh-key
      if ($LASTEXITCODE -ne 0) { return }
    }

    if ($auth -ceq 'gh') {
      $raw = gh auth token --hostname github.com 2>$null
      $message = 'ghbot: no credential in the bot profile; run ghbot login'
    } else {
      $raw = op item get $item --fields "label=$field" --reveal 2>$null
      $message = 'ghbot: could not read the token from 1Password (is it unlocked?)'
    }
    if ($LASTEXITCODE -ne 0 -or $raw -isnot [string] -or [string]::IsNullOrWhiteSpace($raw)) {
      [Console]::Error.WriteLine($message)
      $global:LASTEXITCODE = 1
      return
    }

    $env:GH_TOKEN = $raw.Trim()
    $login = gh api --hostname github.com user --jq .login 2>$null
    if ($LASTEXITCODE -ne 0 -or $login -isnot [string] -or $login -cne 'wolfstarbot') {
      [Console]::Error.WriteLine('ghbot: could not verify the credential as wolfstarbot on github.com; no command was run')
      $global:LASTEXITCODE = 1
      return
    }
    if ($whoami -or $isLogin) {
      $login
    } else {
      $env:GH_REPO = "github.com/$repo"
      gh @passArgs
    }
  } finally {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') }
  }
}
