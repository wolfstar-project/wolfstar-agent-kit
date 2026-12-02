#Requires -Version 7.0
# Installs the daily worktree sweep as a Windows scheduled task.
#
# The Windows twin of worktree-sweep-service.sh, which installs a systemd timer.
# Usage: worktree-sweep-task.ps1 update --root DIRECTORY [--apply] [--days DAYS] [--at HH:mm]
#        worktree-sweep-task.ps1 status
#        worktree-sweep-task.ps1 remove
#
# `update` starts in dry-run mode: the task only reports what it would remove, in
# the log file that `status` prints. Run `update --apply` once the report names
# nothing you want to keep. The task runs as you, only while you are signed in,
# and starts a missed run when you sign in again.
#
# The script declares no param block, so PowerShell binds every argument to
# $args and none of them to a parameter of its own.

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$script:TaskName = 'Wolfstar Worktree Sweep'
$script:TaskPath = '\Wolfstar\'
$script:SourceDirectory = $PSScriptRoot

function Get-SweepHome {
  if ($IsWindows -and $env:USERPROFILE) { return $env:USERPROFILE }
  if ($env:HOME) { return $env:HOME }
  return $HOME
}

function Get-InstalledSweepPath([string]$UserHome = (Get-SweepHome)) {
  return [System.IO.Path]::Combine($UserHome, '.local', 'bin', 'git-worktree-sweep.ps1')
}

function Get-SweepLogPath([string]$UserHome = (Get-SweepHome)) {
  $base = if ($IsWindows -and $env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { [System.IO.Path]::Combine($UserHome, '.local', 'state') }
  return [System.IO.Path]::Combine($base, 'wolfstar-agent-kit', 'worktree-sweep.log')
}

# The command line the task runs. Pure: it reads no file and no environment, so
# the tests drive it directly. Every path is quoted, because a user name or a
# project folder can hold a space.
function Get-SweepTaskArguments([string]$ScriptPath, [string]$Root, [string]$LogPath, [int]$Days, [bool]$Apply) {
  $parts = [System.Collections.Generic.List[string]]::new()
  $parts.Add('-NoProfile -NonInteractive -WindowStyle Hidden')
  $parts.Add("-File `"$ScriptPath`"")
  if ($Apply) { $parts.Add('--apply') }
  $parts.Add("--days $Days")
  $parts.Add("--log `"$LogPath`"")
  $parts.Add("`"$Root`"")
  return ($parts -join ' ')
}

# Writes the next file beside the target and renames it, so a sweep that is
# running never reads a half copied script.
function Install-SweepScript([string]$Source, [string]$Target) {
  $directory = [System.IO.Path]::GetDirectoryName($Target)
  New-Item -ItemType Directory -Force -Path $directory | Out-Null
  $next = "$Target.next.$PID"
  Copy-Item -LiteralPath $Source -Destination $next -Force
  Move-Item -LiteralPath $next -Destination $Target -Force
}

function Show-TaskUsage {
  [Console]::Error.WriteLine('Usage: worktree-sweep-task.ps1 update --root DIRECTORY [--apply] [--days DAYS] [--at HH:mm]')
  [Console]::Error.WriteLine('       worktree-sweep-task.ps1 status')
  [Console]::Error.WriteLine('       worktree-sweep-task.ps1 remove')
}

function Stop-Task([string]$Message) {
  [Console]::Error.WriteLine($Message)
  exit 1
}

function Assert-TaskScheduler {
  if (-not $IsWindows) { Stop-Task 'The scheduled task needs Windows Task Scheduler. On Linux use worktree-sweep-service.sh.' }
}

function Read-UpdateOptions([string[]]$Arguments) {
  $options = @{ Root = $null; Apply = $false; Days = 1; At = '04:30' }
  $index = 0
  while ($index -lt $Arguments.Count) {
    switch -CaseSensitive ($Arguments[$index]) {
      '--apply' { $options.Apply = $true }
      '--root' {
        $index++
        if ($index -ge $Arguments.Count) { return $null }
        $options.Root = $Arguments[$index]
      }
      '--days' {
        $index++
        if ($index -ge $Arguments.Count -or $Arguments[$index] -notmatch '^[0-9]+$') { return $null }
        $options.Days = [int]$Arguments[$index]
      }
      '--at' {
        $index++
        if ($index -ge $Arguments.Count -or $Arguments[$index] -notmatch '^([01][0-9]|2[0-3]):[0-5][0-9]$') { return $null }
        $options.At = $Arguments[$index]
      }
      default { return $null }
    }
    $index++
  }
  if (-not $options.Root) { return $null }
  return $options
}

function Invoke-TaskUpdate([string[]]$Arguments) {
  $options = Read-UpdateOptions $Arguments
  if (-not $options) { Show-TaskUsage; return 2 }
  Assert-TaskScheduler
  if (-not (Test-Path -LiteralPath $options.Root -PathType Container)) { Stop-Task "The scan root does not exist: $($options.Root)" }
  $source = Join-Path $script:SourceDirectory 'worktree-sweep.ps1'
  if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Stop-Task "The worktree sweep source does not exist: $source" }
  $pwsh = (Get-Process -Id $PID).Path

  $installed = Get-InstalledSweepPath
  Install-SweepScript $source $installed
  $arguments = Get-SweepTaskArguments $installed ([System.IO.Path]::GetFullPath($options.Root)) (Get-SweepLogPath) $options.Days $options.Apply

  $action = New-ScheduledTaskAction -Execute $pwsh -Argument $arguments
  $trigger = New-ScheduledTaskTrigger -Daily -At $options.At
  $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
  # Run behind your own work: the sweep is not urgent.
  $settings.Priority = 7
  $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
  [void](Register-ScheduledTask -TaskName $script:TaskName -TaskPath $script:TaskPath -Action $action `
      -Trigger $trigger -Settings $settings -Principal $principal `
      -Description 'Removes clean, integrated Git worktrees. See scripts/worktree-sweep.ps1.' -Force)

  [Console]::Out.WriteLine("Installed the worktree sweep task, daily at $($options.At).")
  if ($options.Apply) {
    [Console]::Out.WriteLine('It removes worktrees. The report is in the log file below.')
  } else {
    [Console]::Out.WriteLine('It only reports for now. Read the log after its first run, then run update again with --apply.')
  }
  [Console]::Out.WriteLine("Log: $(Get-SweepLogPath)")
  return 0
}

function Invoke-TaskStatus {
  Assert-TaskScheduler
  $task = Get-ScheduledTask -TaskName $script:TaskName -TaskPath $script:TaskPath -ErrorAction SilentlyContinue
  if (-not $task) { Stop-Task 'The worktree sweep task is not installed. Run update --root DIRECTORY first.' }
  $info = Get-ScheduledTaskInfo -InputObject $task
  $arguments = [string]$task.Actions[0].Arguments
  $mode = if ($arguments -match '(^|\s)--apply(\s|$)') { 'apply (removes worktrees)' } else { 'dry-run (only reports)' }
  [Console]::Out.WriteLine("State:       $($task.State)")
  [Console]::Out.WriteLine("Mode:        $mode")
  [Console]::Out.WriteLine("Next run:    $($info.NextRunTime)")
  [Console]::Out.WriteLine("Last run:    $($info.LastRunTime)")
  [Console]::Out.WriteLine("Last result: $($info.LastTaskResult)")
  $log = Get-SweepLogPath
  if (Test-Path -LiteralPath $log) {
    [Console]::Out.WriteLine("Log:         $log")
    Get-Content -LiteralPath $log -Tail 20 | ForEach-Object { [Console]::Out.WriteLine("  $_") }
  } else {
    [Console]::Out.WriteLine('Log:         none yet')
  }
  return 0
}

function Invoke-TaskRemove {
  Assert-TaskScheduler
  if (-not (Get-ScheduledTask -TaskName $script:TaskName -TaskPath $script:TaskPath -ErrorAction SilentlyContinue)) {
    [Console]::Out.WriteLine('The worktree sweep task is not installed.')
    return 0
  }
  Unregister-ScheduledTask -TaskName $script:TaskName -TaskPath $script:TaskPath -Confirm:$false
  [Console]::Out.WriteLine('Removed the worktree sweep task. The installed script and the log stay.')
  return 0
}

function Invoke-WorktreeSweepTask([string[]]$Arguments) {
  $command = if ($Arguments.Count -gt 0) { $Arguments[0] } else { '' }
  $rest = @(if ($Arguments.Count -gt 1) { $Arguments[1..($Arguments.Count - 1)] })
  switch -CaseSensitive ($command) {
    'update' { return Invoke-TaskUpdate $rest }
    'status' { if ($rest.Count -gt 0) { Show-TaskUsage; return 2 } return Invoke-TaskStatus }
    'remove' { if ($rest.Count -gt 0) { Show-TaskUsage; return 2 } return Invoke-TaskRemove }
    default { Show-TaskUsage; return 2 }
  }
}

# Dot sourcing loads the functions for the tests and runs nothing.
if ($MyInvocation.InvocationName -ne '.') { exit (Invoke-WorktreeSweepTask $args) }
