#Requires -Version 7.0
# WorktreeCreate: create Claude Code worktrees with wt, never under .claude/worktrees.
# The twin of wt-worktree-create.sh. Claude Code reads the last stdout line as the path,
# so every other line goes to stderr.
. "$PSScriptRoot/check-config.ps1"

function Stop-WorktreeCreate([string]$Message) {
  [Console]::Error.WriteLine($Message)
  exit 1
}

$hook = Read-HookInput
$name = Get-HookField $hook 'name'
$cwd = Get-HookField $hook 'cwd'

if ($name -cnotmatch '^[A-Za-z0-9._-]+\z') { Stop-WorktreeCreate "WorktreeCreate needs a simple worktree name, got: $name" }
$start = if ($cwd -eq '') { '.' } else { $cwd }
$repo = "$(& git -C $start rev-parse --show-toplevel 2>$null)".Trim()
if ($LASTEXITCODE -ne 0 -or $repo -eq '') { Stop-WorktreeCreate "WorktreeCreate ran outside a git repository: $cwd" }
# The new worktree starts from the caller's exact commit, as git worktree add would.
$base = "$(& git -C $repo rev-parse HEAD 2>$null)".Trim()
if ($LASTEXITCODE -ne 0 -or $base -eq '') { Stop-WorktreeCreate "WorktreeCreate could not read HEAD in $repo" }
$branch = "worktree-$name"

if ($null -eq (Get-Command wt -CommandType Application -ErrorAction SilentlyContinue)) {
  Stop-WorktreeCreate "wt is not installed, so $branch cannot be created in $repo."
}
& wt -C $repo -y switch --create $branch --base $base --no-cd 2>&1 | ForEach-Object { [Console]::Error.WriteLine("$_") }
if ($LASTEXITCODE -ne 0) {
  Stop-WorktreeCreate "wt could not create $branch in $repo. Run wt switch --create $branch --base $base there to see why."
}

# wt list emits schema 1 (an array) or schema 2 (items), depending on user config.
$path = ''
try {
  $listing = (@(& wt -C $repo list --format=json 2>$null) -join "`n") | ConvertFrom-Json -Depth 20
  $entries = if ($null -ne $listing -and $null -ne $listing.PSObject.Properties['items']) { $listing.items } else { $listing }
  $match = @($entries) | Where-Object { (Get-HookField $_ 'branch') -ceq $branch } | Select-Object -First 1
  $path = Get-HookField $match 'worktree', 'path'
  if ($path -eq '') { $path = Get-HookField $match 'path' }
}
catch [System.ArgumentException] { $path = '' }
if ($path -eq '' -or -not (Test-Path -LiteralPath $path -PathType Container)) {
  Stop-WorktreeCreate "wt created $branch but listed no worktree path for it."
}
[Console]::Out.Write("$path`n")
