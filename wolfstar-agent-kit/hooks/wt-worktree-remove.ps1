#Requires -Version 7.0
# WorktreeRemove: remove a worktree wt-worktree-create.ps1 made, through wt and never with force.
# The twin of wt-worktree-remove.sh. wt refuses a worktree with uncommitted work, so the worktree
# and its branch stay.
. "$PSScriptRoot/check-config.ps1"

function Stop-WorktreeRemove([string]$Message) {
  [Console]::Error.WriteLine($Message)
  exit 1
}

$path = Get-HookField (Read-HookInput) 'worktree_path'
if ($path -eq '' -or -not (Test-Path -LiteralPath $path -PathType Container)) { exit 0 }
$branch = "$(& git -C $path branch --show-current 2>$null)".Trim()
if ($branch -eq '') { Stop-WorktreeRemove "WorktreeRemove found no branch at $path. Remove it with wt remove." }
if ($null -eq (Get-Command wt -CommandType Application -ErrorAction SilentlyContinue)) {
  Stop-WorktreeRemove "wt is not installed, so $branch stays at $path."
}
& wt -C $path remove $branch --foreground 2>&1 | ForEach-Object { [Console]::Error.WriteLine("$_") }
if ($LASTEXITCODE -ne 0) {
  Stop-WorktreeRemove "wt kept $branch at $path. Commit or discard its changes, then run wt remove $branch."
}
