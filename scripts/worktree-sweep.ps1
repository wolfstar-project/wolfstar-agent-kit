#Requires -Version 7.0
# Removes clean, integrated Git worktrees older than a number of days.
#
# The PowerShell twin of worktree-sweep.sh, for Windows hosts without bash.
# Usage: worktree-sweep.ps1 [--apply] [--days DAYS] [--log FILE] [ROOT]
#
# The script declares no param block, so PowerShell binds every argument to
# $args and none of them to a parameter of its own. That keeps `--apply` and
# `--days` spelled as the bash script spells them.
#
# It keeps every rule of the bash script and adds two for Windows:
#
# - Windows cannot tell which process works inside a directory. A process counts
#   as live here when its command line or executable names the worktree. On
#   Linux the script reads /proc/<pid>/cwd, as bash does.
# - Git status does not list ignored files, and removal deletes them. A worktree
#   keeps its place when it holds an ignored file that is neither regenerable
#   (node_modules, .nuxt, .output) nor a byte for byte copy of the same path in
#   the primary checkout, such as an .env that Worktrunk seeded.
#
# Like the bash script, it also deletes leftover local branches, whatever their name. T3 Code removes a
# worktree but keeps its branch, and a merged pull request leaves its branch
# behind, so they pile up. A branch goes only when no worktree has it checked out,
# it is not the default branch, it is old enough, and the same proof as for a
# worktree shows it integrated. The ref is deleted against the exact commit that
# was checked, so a branch that moved in between stays.
#
# Without --apply the script only reports. `ready` names a worktree it would
# remove, and `branch-ready` a branch.

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$script:RegenerableIgnored = @('node_modules', '.nuxt', '.output')
$script:PrunedDirectories = @('node_modules', 'vendor', '.cache', '.local')
$script:CopyLimit = 500
$script:BranchPrefixes = @('refs/heads/')
$script:DefaultBranchNames = @('main', 'master')
$script:Counts = $null
$script:LogPath = $null
$script:Now = 0
$script:TargetPatchIds = @{}
$script:ProcessSnapshot = $null
$script:ProcessSnapshotTime = 0
$script:PrimaryPath = ''
$script:CheckedOut = $null

function Show-Usage {
  [Console]::Error.WriteLine('Usage: worktree-sweep.ps1 [--apply] [--days DAYS] [--log FILE] [ROOT]')
}

function Write-SweepLine([string]$Line, [switch]$ToError) {
  if ($ToError) { [Console]::Error.WriteLine($Line) } else { [Console]::Out.WriteLine($Line) }
  if ($script:LogPath) {
    try { Add-Content -LiteralPath $script:LogPath -Value $Line -Encoding utf8 } catch { }
  }
}

function Write-Kept([string]$Path, [string]$Reason, [string]$Detail = '') {
  $line = "kept`t$Path`treason=$Reason"
  if ($Detail) { $line += "`t$Detail" }
  Write-SweepLine $line
  $script:Counts.Kept++
}

function Write-SweepError([string]$Path, [string]$Reason) {
  Write-SweepLine "error`t$Path`treason=$Reason" -ToError
  $script:Counts.Errors++
}

# Runs one program without a shell, so no argument is parsed twice and a
# program that writes to stderr never raises a PowerShell error. A program that
# cannot start reports exit code 127, and one that outlives its timeout 124.
function Invoke-Native {
  param(
    [Parameter(Mandatory)][string]$File,
    [string[]]$Arguments = @(),
    [string]$InputText,
    [int]$TimeoutSeconds = 120,
    [hashtable]$Environment = @{},
    [System.Text.Encoding]$Encoding = [System.Text.UTF8Encoding]::new($false)
  )
  $info = [System.Diagnostics.ProcessStartInfo]::new($File)
  foreach ($argument in $Arguments) { $info.ArgumentList.Add($argument) }
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true
  $info.RedirectStandardError = $true
  $info.StandardOutputEncoding = $Encoding
  $info.StandardErrorEncoding = $Encoding
  $hasInput = $PSBoundParameters.ContainsKey('InputText')
  $info.RedirectStandardInput = $hasInput
  if ($hasInput) { $info.StandardInputEncoding = $Encoding }
  foreach ($name in $Environment.Keys) { $info.Environment[$name] = [string]$Environment[$name] }

  try {
    $process = [System.Diagnostics.Process]::Start($info)
  } catch {
    return [pscustomobject]@{ ExitCode = 127; Stdout = ''; Stderr = $_.Exception.Message }
  }
  try {
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    if ($hasInput) {
      try { $process.StandardInput.Write($InputText) } catch { }
      try { $process.StandardInput.Close() } catch { }
    }
    if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
      try { $process.Kill($true) } catch { }
      $process.WaitForExit()
      return [pscustomobject]@{ ExitCode = 124; Stdout = ''; Stderr = "Timed out after $TimeoutSeconds seconds." }
    }
    $process.WaitForExit()
    return [pscustomobject]@{ ExitCode = $process.ExitCode; Stdout = $stdout.Result; Stderr = $stderr.Result }
  } finally {
    $process.Dispose()
  }
}

function Invoke-Git([string]$Repository, [string[]]$Arguments, [string]$InputText, [switch]$Bytes) {
  $parameters = @{
    File        = 'git'
    Arguments   = @('-C', $Repository) + $Arguments
    Environment = @{ GIT_OPTIONAL_LOCKS = '0'; GIT_TERMINAL_PROMPT = '0' }
  }
  if ($PSBoundParameters.ContainsKey('InputText')) { $parameters.InputText = $InputText }
  # Latin 1 maps every byte to one character, so a patch survives the round trip.
  if ($Bytes) { $parameters.Encoding = [System.Text.Encoding]::Latin1 }
  return Invoke-Native @parameters
}

function Get-GitLine([string]$Repository, [string[]]$Arguments) {
  $result = Invoke-Git $Repository $Arguments
  if ($result.ExitCode -ne 0) { return $null }
  return $result.Stdout.Trim()
}

# Fetches must not wait for an interactive credential prompt in a scheduled task.
function Invoke-Fetch([string]$Repository, [string[]]$Extra) {
  $arguments = @('-C', $Repository, '-c', 'credential.interactive=never', 'fetch', '--quiet', '--no-write-fetch-head', 'origin') + $Extra
  $result = Invoke-Native -File 'git' -Arguments $arguments -TimeoutSeconds 60 -Environment @{ GIT_TERMINAL_PROMPT = '0' }
  return $result.ExitCode -eq 0
}

function Get-NormalPath([string]$Path) {
  $full = [System.IO.Path]::GetFullPath($Path)
  if ($full.Length -gt 3) { $full = $full.TrimEnd('\', '/') }
  return $full
}

function Test-SamePath([string]$Left, [string]$Right) {
  $comparison = if ($IsWindows) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
  return [string]::Equals((Get-NormalPath $Left), (Get-NormalPath $Right), $comparison)
}

function Get-GitHubRepository([string]$Repository) {
  $url = Get-GitLine $Repository @('remote', 'get-url', 'origin')
  if (-not $url) { return $null }
  if ($url -match '^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+/[^/]+)$') {
    return ($Matches[2] -replace '\.git$', '')
  }
  return $null
}

function Test-ObjectExists([string]$Repository, [string]$Revision) {
  return (Invoke-Git $Repository @('cat-file', '-e', "$Revision^{commit}")).ExitCode -eq 0
}

function Test-Ancestor([string]$Repository, [string]$Ancestor, [string]$Descendant) {
  return (Invoke-Git $Repository @('merge-base', '--is-ancestor', $Ancestor, $Descendant)).ExitCode -eq 0
}

# Git cannot recognise an old squash merge after later edits touch the same files.
# A merged pull request supplies the missing link between source and destination.
function Test-GitHubIntegrated([string]$Repository, [string]$Head, [string]$Branch, [string]$Slug) {
  if (-not $Slug) { return $false }
  $owner, $name = $Slug.Split('/', 2)
  $query = 'query($owner:String!,$name:String!,$branch:String!) {
      repository(owner:$owner,name:$name) {
        nameWithOwner
        pullRequests(headRefName:$branch,first:100,orderBy:{field:UPDATED_AT,direction:DESC}) {
          pageInfo { hasNextPage }
          nodes { number state headRefOid headRepository { nameWithOwner }
            baseRepository { nameWithOwner } baseRefName mergeCommit { oid } }
        }
      }
    }'
  $result = Invoke-Native -File 'gh' -TimeoutSeconds 60 -Arguments @(
    'api', '--hostname', 'github.com', 'graphql',
    '-f', "owner=$owner", '-f', "name=$name", '-f', "branch=$Branch", '-f', "query=$query")
  if ($result.ExitCode -eq 127) { Write-SweepError $Repository 'github-unavailable'; return $false }
  if ($result.ExitCode -ne 0) { Write-SweepError $Repository 'github-query-failed'; return $false }
  try { $response = $result.Stdout | ConvertFrom-Json -Depth 20 } catch { Write-SweepError $Repository 'github-history-incomplete'; return $false }

  # Incomplete history must never hide an open pull request using this branch.
  $errors = if ($response.PSObject.Properties['errors']) { $response.errors } else { $null }
  $repositoryData = if ($response.PSObject.Properties['data'] -and $response.data) { $response.data.repository } else { $null }
  if ($errors -or -not $repositoryData -or $repositoryData.pullRequests.pageInfo.hasNextPage -ne $false) {
    Write-SweepError $Repository 'github-history-incomplete'
    return $false
  }
  $nodes = @($repositoryData.pullRequests.nodes)
  if (@($nodes | Where-Object { $_.state -eq 'OPEN' }).Count -gt 0) { return $false }

  # The origin URL can carry an old or differently cased name. GitHub still
  # resolves it, and the canonical name in the response decides the match.
  $canonical = [string]$repositoryData.nameWithOwner
  foreach ($node in $nodes) {
    if ($node.state -ne 'MERGED' -or -not $node.mergeCommit -or -not $node.baseRepository) { continue }
    if (-not [string]::Equals($node.baseRepository.nameWithOwner, $canonical, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
    $number = [string]$node.number
    $prHead = [string]$node.headRefOid
    $merge = [string]$node.mergeCommit.oid
    $base = [string]$node.baseRefName
    if ($number -notmatch '^[0-9]+$' -or $prHead -notmatch '^[0-9a-f]{40}$' -or $merge -notmatch '^[0-9a-f]{40}$') { continue }
    if ((Invoke-Native -File 'git' -Arguments @('check-ref-format', "refs/heads/$base")).ExitCode -ne 0) { continue }
    if ($Branch -ceq $base) { continue }
    if (-not (Test-ObjectExists $Repository $prHead)) {
      if (-not (Invoke-Fetch $Repository @("refs/pull/$number/head"))) { continue }
    }
    if (-not (Test-Ancestor $Repository $Head $prHead)) { continue }
    # All origin heads were fetched and pruned before inspection. Never fall back
    # to a local branch when the pull request's destination has been deleted.
    if (-not (Test-Ancestor $Repository $merge "refs/remotes/origin/$base")) { continue }
    return $true
  }
  return $false
}

function Get-CreatedTime([string]$Path) {
  $item = Get-Item -LiteralPath (Join-Path $Path '.git') -Force -ErrorAction SilentlyContinue
  if (-not $item) { return 0 }
  $created = [DateTimeOffset]::new($item.CreationTimeUtc).ToUnixTimeSeconds()
  # Some file systems report no birth time and answer with the epoch.
  if ($created -le 86400) { $created = [DateTimeOffset]::new($item.LastWriteTimeUtc).ToUnixTimeSeconds() }
  if ($created -le 86400) { return 0 }
  return $created
}

function Get-DefaultTarget([string]$Repository) {
  $remoteHead = Get-GitLine $Repository @('symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD')
  if ($remoteHead -and (Invoke-Git $Repository @('show-ref', '--verify', '--quiet', $remoteHead)).ExitCode -eq 0) { return $remoteHead }
  foreach ($candidate in @('refs/remotes/origin/main', 'refs/heads/main')) {
    if ((Invoke-Git $Repository @('show-ref', '--verify', '--quiet', $candidate)).ExitCode -eq 0) { return $candidate }
  }
  $primaryBranch = Get-GitLine $Repository @('symbolic-ref', '--quiet', 'HEAD')
  if ($primaryBranch -and (Invoke-Git $Repository @('show-ref', '--verify', '--quiet', $primaryBranch)).ExitCode -eq 0) { return $primaryBranch }
  return $null
}

function Get-PatchIds([string]$Text) {
  $result = Invoke-Native -File 'git' -Arguments @('patch-id', '--stable') -InputText $Text -Encoding ([System.Text.Encoding]::Latin1)
  if ($result.ExitCode -ne 0) { return $null }
  # NoEnumerate keeps a single id or none an array, so callers can count it.
  Write-Output -NoEnumerate @($result.Stdout -split "`n" | Where-Object { $_ } | ForEach-Object { ($_ -split '\s+')[0] })
}

function Test-Integrated([string]$Repository, [string]$Head, [string]$Target) {
  if (Test-Ancestor $Repository $Head $Target) { return $true }
  if ((Invoke-Git $Repository @('diff', '--quiet', "$Target...$Head", '--')).ExitCode -eq 0) { return $true }
  $headTree = Get-GitLine $Repository @('rev-parse', "$Head^{tree}")
  $targetTree = Get-GitLine $Repository @('rev-parse', "$Target^{tree}")
  if (-not $headTree -or -not $targetTree) { return $false }
  if ($headTree -eq $targetTree) { return $true }
  $merged = Invoke-Git $Repository @('merge-tree', '--write-tree', $Target, $Head)
  if ($merged.ExitCode -eq 0 -and $merged.Stdout.Trim() -eq $targetTree) { return $true }

  # Later edits can make an already integrated squash merge conflict.
  # Match the complete branch patch against recent destination commits.
  $diff = Invoke-Git $Repository @('diff', "$Target...$Head", '--') -Bytes
  if ($diff.ExitCode -ne 0) { return $false }
  $patchIds = Get-PatchIds $diff.Stdout
  if ($null -eq $patchIds -or $patchIds.Count -eq 0) { return $false }
  $key = "${Repository}:$targetTree"
  if (-not $script:TargetPatchIds.ContainsKey($key)) {
    $log = Invoke-Git $Repository @('log', '--max-count=256', '--no-merges', '--format=medium', '-p', $Target, '--') -Bytes
    if ($log.ExitCode -ne 0) { return $false }
    $known = Get-PatchIds $log.Stdout
    if ($null -eq $known) { return $false }
    $script:TargetPatchIds[$key] = [System.Collections.Generic.HashSet[string]]::new([string[]]$known)
  }
  return $script:TargetPatchIds[$key].Contains($patchIds[0])
}

function Test-LiveClaim([string]$Path, [string]$CommonGitDir) {
  $directory = Join-Path $CommonGitDir 'wolfstar-agent-kit/worktree-claims'
  if (-not (Test-Path -LiteralPath $directory)) { return $false }
  foreach ($file in Get-ChildItem -LiteralPath $directory -Filter '*.json' -File -ErrorAction SilentlyContinue) {
    try { $claim = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json } catch { continue }
    if (-not $claim.PSObject.Properties['worktree'] -or -not $claim.worktree) { continue }
    if (-not (Test-SamePath ([string]$claim.worktree) $Path)) { continue }
    $durable = $claim.PSObject.Properties['durable'] -and $claim.durable -eq $true
    $expires = if ($claim.PSObject.Properties['expires_epoch'] -and $claim.expires_epoch) { [long]$claim.expires_epoch } else { 0 }
    if ($durable -or $expires -gt $script:Now) { return $true }
  }
  return $false
}

# A command line names a worktree when the path ends at a separator, a quote,
# whitespace, or the end, so `repo.fix-a` never matches `repo.fix-a-b`.
function New-PathPattern([string]$Path) {
  $forms = @($Path, $Path.Replace('\', '/'), $Path.Replace('/', '\')) | Select-Object -Unique
  $alternatives = ($forms | ForEach-Object { [regex]::Escape($_) }) -join '|'
  $options = if ($IsWindows) { [System.Text.RegularExpressions.RegexOptions]::IgnoreCase } else { [System.Text.RegularExpressions.RegexOptions]::None }
  return [regex]::new("(?:$alternatives)(?=`$|[\\/""'\s;:,])", $options)
}

# Listing every process takes about a second on Windows, so one listing serves
# every worktree checked within the same few seconds.
function Get-ProcessSnapshot {
  if (-not $script:ProcessSnapshot -or ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - $script:ProcessSnapshotTime) -gt 5) {
    $script:ProcessSnapshot = @(Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue)
    $script:ProcessSnapshotTime = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  }
  return $script:ProcessSnapshot
}

function Test-LiveProcess([string]$Path) {
  if ($IsLinux) {
    # Processes can exit during this scan. Ignore vanished or inaccessible entries.
    foreach ($directory in [System.IO.Directory]::EnumerateDirectories('/proc')) {
      if ([System.IO.Path]::GetFileName($directory) -notmatch '^[0-9]+$') { continue }
      try { $cwd = [System.IO.FileInfo]::new("$directory/cwd").LinkTarget } catch { continue }
      if (-not $cwd) { continue }
      if ($cwd -ceq $Path -or $cwd.StartsWith("$Path/", [System.StringComparison]::Ordinal)) { return $true }
    }
    return $false
  }
  $pattern = New-PathPattern $Path
  if ($IsWindows) {
    foreach ($process in Get-ProcessSnapshot) {
      if ($process.ProcessId -eq $PID) { continue }
      foreach ($text in @($process.CommandLine, $process.ExecutablePath)) {
        if ($text -and $pattern.IsMatch($text)) { return $true }
      }
    }
    return $false
  }
  $listing = Invoke-Native -File 'ps' -Arguments @('-axww', '-o', 'command=')
  return $listing.ExitCode -eq 0 -and $pattern.IsMatch($listing.Stdout)
}

function Get-FileDigest([string]$Path) {
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

# A file is a copy when the primary checkout holds the same bytes at the same path.
function Test-CopyOfPrimary([string]$Primary, [string]$Worktree, [string]$Relative) {
  $mine = Join-Path $Worktree $Relative
  $theirs = Join-Path $Primary $Relative
  $item = Get-Item -LiteralPath $mine -Force -ErrorAction SilentlyContinue
  $other = Get-Item -LiteralPath $theirs -Force -ErrorAction SilentlyContinue
  if (-not $item -or -not $other -or $item.PSIsContainer -or $other.PSIsContainer) { return $false }
  if ($item.LinkType -or $other.LinkType) { return $false }
  if ($item.Length -ne $other.Length) { return $false }
  return (Get-FileDigest $mine) -eq (Get-FileDigest $theirs)
}

function Test-DisposableIgnored([string]$Primary, [string]$Worktree, [string]$Entry) {
  $relative = $Entry.TrimEnd('/')
  $leaf = ($relative -split '/')[-1]
  if ($script:RegenerableIgnored -contains $leaf) { return $true }
  $native = $relative.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
  $item = Get-Item -LiteralPath (Join-Path $Worktree $native) -Force -ErrorAction SilentlyContinue
  if (-not $item) { return $false }
  if (-not $item.PSIsContainer) { return Test-CopyOfPrimary $Primary $Worktree $native }
  if ($item.LinkType) { return $false }
  $files = @(Get-ChildItem -LiteralPath $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Select-Object -First ($script:CopyLimit + 1))
  if ($files.Count -gt $script:CopyLimit) { return $false }
  foreach ($file in $files) {
    $inside = [System.IO.Path]::GetRelativePath($Worktree, $file.FullName)
    if (-not (Test-CopyOfPrimary $Primary $Worktree $inside)) { return $false }
  }
  return $true
}

# Returns the reason a worktree must stay, or $null. The first four reasons
# read local state only, so the caller repeats them just before removal.
function Get-LocalBlocker($Worktree, [string]$Primary, [string]$CommonGitDir) {
  $status = Invoke-Git $Worktree.Path @('-c', 'core.quotepath=false', 'status', '--porcelain=v1', '--untracked-files=normal', '--ignored=traditional')
  if ($status.ExitCode -ne 0) { return [pscustomobject]@{ Reason = 'status-failed'; Detail = '' } }
  $lines = @($status.Stdout -split "`n" | ForEach-Object { $_.TrimEnd("`r") } | Where-Object { $_ })
  if (@($lines | Where-Object { -not $_.StartsWith('!! ') }).Count -gt 0) { return [pscustomobject]@{ Reason = 'dirty'; Detail = '' } }

  $blocking = @($lines | ForEach-Object { $_.Substring(3).Trim('"') } |
      Where-Object { -not (Test-DisposableIgnored $Primary $Worktree.Path $_) })
  if ($blocking.Count -gt 0) {
    $shown = ($blocking | Select-Object -First 5) -join ','
    if ($blocking.Count -gt 5) { $shown += ",+$($blocking.Count - 5) more" }
    return [pscustomobject]@{ Reason = 'ignored-files'; Detail = "files=$shown" }
  }
  if (Test-LiveClaim $Worktree.Path $CommonGitDir) { return [pscustomobject]@{ Reason = 'claimed'; Detail = '' } }
  if (Test-LiveProcess $Worktree.Path) { return [pscustomobject]@{ Reason = 'active-process'; Detail = '' } }
  return $null
}

function Read-Worktrees([string]$Repository) {
  $listed = Invoke-Git $Repository @('worktree', 'list', '--porcelain', '-z')
  $found = [System.Collections.Generic.List[object]]::new()
  if ($listed.ExitCode -ne 0) { return $found }
  $path = ''; $head = ''; $branch = ''; $locked = $false; $primary = $true
  foreach ($field in $listed.Stdout.Split([char]0)) {
    if ($field -eq '') {
      # Every entry counts, even a prunable one, because git refuses to delete
      # a branch that any entry names.
      if ($branch) { [void]$script:CheckedOut.Add($branch) }
      if ($primary) {
        $primary = $false
        $script:PrimaryPath = $path
      } elseif ($path -and (Test-Path -LiteralPath (Join-Path $path '.git')) -and $head -match '^[0-9a-f]{40}$') {
        $found.Add([pscustomobject]@{ Path = (Get-NormalPath $path); Head = $head; Branch = $branch; Locked = $locked })
      }
      $path = ''; $head = ''; $branch = ''; $locked = $false
      continue
    }
    if ($field.StartsWith('worktree ')) { $path = $field.Substring(9) }
    elseif ($field.StartsWith('HEAD ')) { $head = $field.Substring(5) }
    elseif ($field.StartsWith('branch refs/heads/')) { $branch = $field.Substring(18) }
    elseif ($field.StartsWith('locked')) { $locked = $true }
  }
  return $found
}

function Remove-Worktree([string]$WorktrunkPath, [string]$Repository, [string]$Branch) {
  return Invoke-Native -File $WorktrunkPath -TimeoutSeconds 600 -Arguments @('-C', $Repository, 'remove', '--foreground', '--format=json', $Branch)
}

function Invoke-RepositorySweep([string]$Repository, [bool]$Apply, [int]$StaleDays, [string]$WorktrunkPath) {
  $script:Counts.Repos++
  $script:PrimaryPath = ''
  $script:CheckedOut = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
  $worktrees = @(Read-Worktrees $Repository)
  $script:Counts.Worktrees += $worktrees.Count
  # Local-only repositories have no remote integration evidence to refresh.
  if ((Invoke-Git $Repository @('remote', 'get-url', 'origin')).ExitCode -ne 0) {
    foreach ($worktree in $worktrees) { Write-Kept $worktree.Path 'no-origin' }
    return
  }
  if (-not (Invoke-Fetch $Repository @('--prune', '+refs/heads/*:refs/remotes/origin/*'))) {
    Write-SweepError $Repository 'fetch-failed'
    return
  }
  $slug = Get-GitHubRepository $Repository
  $target = Get-DefaultTarget $Repository
  if (-not $target) { Write-SweepError $Repository 'default-branch-missing'; return }
  $primary = if ($script:PrimaryPath) { Get-NormalPath $script:PrimaryPath } else { Get-NormalPath $Repository }
  $commonRaw = Get-GitLine $Repository @('rev-parse', '--path-format=absolute', '--git-common-dir')
  $commonGitDir = if ($commonRaw) { Get-NormalPath $commonRaw } else { Join-Path $primary '.git' }

  foreach ($worktree in $worktrees) {
    $created = Get-CreatedTime $worktree.Path
    if ($created -le 0) { Write-Kept $worktree.Path 'unknown-age'; continue }
    $age = [int][math]::Floor(($script:Now - $created) / 86400)
    if ($age -lt $StaleDays) { continue }
    $script:Counts.Old++

    # Interactive sessions retain their exact Worktree between turns.
    if ($worktree.Branch -match '^agent/session-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$') {
      Write-Kept $worktree.Path 'desktop-session'
      continue
    }
    $blocker = Get-LocalBlocker $worktree $primary $commonGitDir
    if ($blocker) {
      if ($blocker.Reason -eq 'status-failed') { Write-SweepError $worktree.Path 'status-failed' }
      else { Write-Kept $worktree.Path $blocker.Reason $blocker.Detail }
      continue
    }
    if ($worktree.Locked) { Write-Kept $worktree.Path 'locked'; continue }
    if (-not $worktree.Branch) { Write-Kept $worktree.Path 'detached'; continue }

    $proof = 'git'
    if (-not (Test-Integrated $Repository $worktree.Head $target)) { $proof = 'github' }
    if ($proof -eq 'github' -and -not (Test-GitHubIntegrated $Repository $worktree.Head $worktree.Branch $slug)) {
      Write-Kept $worktree.Path 'not-integrated'
      continue
    }

    $script:Counts.Ready++
    if (-not $Apply) {
      Write-SweepLine "ready`t$($worktree.Path)`tbranch=$($worktree.Branch)`tage_days=$age`tstate=integrated"
      continue
    }

    # Remote checks can take time, so the proof is repeated first and the local
    # head, state, and claim are read last, right before removal. Writes may have
    # landed during the remote call, and nothing slow may sit between the final
    # read and the removal.
    $stillIntegrated = if ($proof -eq 'git') { Test-Integrated $Repository $worktree.Head $target }
    else { Test-GitHubIntegrated $Repository $worktree.Head $worktree.Branch $slug }
    if (-not $stillIntegrated) { Write-Kept $worktree.Path 'changed'; continue }
    $currentHead = Get-GitLine $worktree.Path @('rev-parse', 'HEAD')
    $currentBranch = Get-GitLine $worktree.Path @('symbolic-ref', '--quiet', '--short', 'HEAD')
    if ($currentHead -ne $worktree.Head -or $currentBranch -ne $worktree.Branch) { Write-Kept $worktree.Path 'changed'; continue }
    $blocker = Get-LocalBlocker $worktree $primary $commonGitDir
    if ($blocker) {
      if ($blocker.Reason -eq 'status-failed') { Write-SweepError $worktree.Path 'status-failed' }
      else { Write-Kept $worktree.Path $blocker.Reason $blocker.Detail }
      continue
    }

    $removal = Remove-Worktree $WorktrunkPath $Repository $worktree.Branch
    if ($removal.ExitCode -eq 0) {
      $script:Counts.Removed++
      Write-SweepLine "removed`t$($worktree.Path)`tbranch=$($worktree.Branch)"
    } else {
      Write-SweepError $worktree.Path 'worktrunk-remove-failed'
      $detail = ($removal.Stdout + $removal.Stderr).Trim()
      if ($detail) { Write-SweepLine $detail -ToError }
    }
  }
  Invoke-BranchSweep $Repository $Apply $StaleDays $target $slug $commonGitDir
}

# Names of the branches the sweep never deletes: the one the sweep compares
# against, the one origin/HEAD names, the one origin reports as its default when
# origin/HEAD is unset, and the usual names. A repository whose default is
# `develop` or `trunk` stays safe even when its primary checkout sits elsewhere.
function Get-DefaultBranchNames([string]$Repository, [string]$Target) {
  $names = [System.Collections.Generic.List[string]]::new()
  foreach ($name in $script:DefaultBranchNames) { $names.Add($name) }
  if ($Target) { $names.Add(($Target -replace '^refs/(remotes/origin|heads)/', '')) }
  $remoteHead = Get-GitLine $Repository @('symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD')
  if ($remoteHead) {
    $names.Add(($remoteHead -replace '^refs/remotes/origin/', ''))
  } else {
    # Asking origin takes one request, and a failure only means no extra name.
    $remote = Invoke-Native -File 'git' -TimeoutSeconds 30 -Arguments @('-C', $Repository, 'ls-remote', '--symref', 'origin', 'HEAD')
    if ($remote.ExitCode -eq 0 -and $remote.Stdout -match '(?m)^ref:\s+refs/heads/(\S+)\s+HEAD') { $names.Add($Matches[1]) }
  }
  return @($names)
}

# Deletes integrated local branches that no worktree has checked out. The
# worktree pass runs first, because `wt remove` can delete the branch itself and
# a removal frees its branch for this pass. The default branch always stays.
function Invoke-BranchSweep([string]$Repository, [bool]$Apply, [int]$StaleDays, [string]$Target, [string]$Slug, [string]$CommonGitDir) {
  # Removal can free a branch, so read the checkouts again.
  $script:CheckedOut = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
  [void](Read-Worktrees $Repository)
  $protectedBranches = Get-DefaultBranchNames $Repository $Target
  $listed = Invoke-Git $Repository (@('for-each-ref', '--format=%(refname)%09%(objectname)%09%(committerdate:unix)') + $script:BranchPrefixes)
  if ($listed.ExitCode -ne 0) { return }
  foreach ($line in ($listed.Stdout -split "`n")) {
    $fields = $line.TrimEnd("`r").Split("`t")
    if ($fields.Count -ne 3 -or -not $fields[0].StartsWith('refs/heads/')) { continue }
    $branch = $fields[0].Substring(11); $head = $fields[1]
    if ($head -notmatch '^[0-9a-f]{40}$' -or $fields[2] -notmatch '^[0-9]+$') { continue }
    if ($script:CheckedOut.Contains($branch)) { continue }
    if ($protectedBranches -ccontains $branch) { continue }
    # A branch cut from main carries main's old commit date, so the age also
    # counts from the last write to the branch's own reflog.
    $touched = [long]$fields[2]
    $reflog = Join-Path $CommonGitDir ('logs/refs/heads/' + $branch)
    if (Test-Path -LiteralPath $reflog -PathType Leaf) {
      $written = [DateTimeOffset]::new((Get-Item -LiteralPath $reflog -Force).LastWriteTimeUtc).ToUnixTimeSeconds()
      if ($written -gt $touched) { $touched = $written }
    }
    $age = [int][math]::Floor(($script:Now - $touched) / 86400)
    if ($age -lt $StaleDays) { continue }
    if ((Invoke-Native -File 'git' -Arguments @('check-ref-format', "refs/heads/$branch")).ExitCode -ne 0) { continue }

    if (-not (Test-Integrated $Repository $head $Target) -and -not (Test-GitHubIntegrated $Repository $head $branch $Slug)) {
      Write-SweepLine "branch-kept`t$Repository`tbranch=$branch`treason=not-integrated"
      continue
    }
    $script:Counts.BranchReady++
    if (-not $Apply) {
      Write-SweepLine "branch-ready`t$Repository`tbranch=$branch`tage_days=$age`tstate=integrated"
      continue
    }
    # The proof above can take a while, and a person may have checked the branch
    # out since. Read the checkouts again, right before the delete.
    $script:CheckedOut = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    [void](Read-Worktrees $Repository)
    if ($script:CheckedOut.Contains($branch)) {
      Write-SweepLine "branch-kept`t$Repository`tbranch=$branch`treason=checked-out"
      $script:Counts.BranchReady--
      continue
    }
    # The expected old value makes git refuse when the branch moved after the proof.
    $deleted = Invoke-Git $Repository @('update-ref', '-d', "refs/heads/$branch", $head)
    if ($deleted.ExitCode -eq 0) {
      # update-ref leaves the branch's upstream settings behind.
      [void](Invoke-Git $Repository @('config', '--remove-section', "branch.$branch"))
      $script:Counts.BranchRemoved++
      Write-SweepLine "branch-removed`t$Repository`tbranch=$branch"
    } else {
      Write-SweepError $Repository "branch-delete-failed:$branch"
    }
  }
}

# Finds the repositories two to four levels under the root, as the bash script
# does. A linked worktree has a .git file, so only a primary checkout matches.
function Find-Repositories([string]$Root) {
  $found = [System.Collections.Generic.List[string]]::new()
  $pending = [System.Collections.Generic.Queue[object]]::new()
  $pending.Enqueue(@($Root, 0))
  while ($pending.Count -gt 0) {
    $entry = $pending.Dequeue()
    $directory = [string]$entry[0]; $depth = [int]$entry[1]
    if ($depth -ge 1 -and (Test-Path -LiteralPath (Join-Path $directory '.git') -PathType Container)) { $found.Add($directory) }
    if ($depth -ge 3) { continue }
    try { $children = @([System.IO.Directory]::EnumerateDirectories($directory)) } catch { continue }
    foreach ($child in $children) {
      $name = [System.IO.Path]::GetFileName($child)
      if ($name -eq '.git' -or $script:PrunedDirectories -contains $name) { continue }
      # find does not follow links by default, and a link can loop back.
      try { if ([System.IO.File]::GetAttributes($child).HasFlag([System.IO.FileAttributes]::ReparsePoint)) { continue } } catch { continue }
      $pending.Enqueue(@($child, ($depth + 1)))
    }
  }
  return $found
}

function Resolve-WorktrunkPath {
  if ($env:WORKTREE_SWEEP_WT) { return $env:WORKTREE_SWEEP_WT }
  # Windows Terminal owns `wt`, so Worktrunk installs there as `git-wt`.
  $names = if ($IsWindows) { @('git-wt') } else { @('wt', 'git-wt') }
  foreach ($name in $names) {
    $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
  }
  return $null
}

function Invoke-WorktreeSweep([string[]]$Arguments) {
  $apply = $false
  $staleDays = 1
  $root = if ($env:USERPROFILE -and $IsWindows) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { $HOME }
  $index = 0
  while ($index -lt $Arguments.Count) {
    $argument = $Arguments[$index]
    switch -CaseSensitive ($argument) {
      '--apply' { $apply = $true }
      '--days' {
        $index++
        if ($index -ge $Arguments.Count -or $Arguments[$index] -notmatch '^[0-9]+$') { Show-Usage; return 2 }
        $staleDays = [int]$Arguments[$index]
      }
      '--log' {
        $index++
        if ($index -ge $Arguments.Count) { Show-Usage; return 2 }
        $script:LogPath = [System.IO.Path]::GetFullPath($Arguments[$index])
      }
      { $_ -ceq '-h' -or $_ -ceq '--help' } { Show-Usage; return 0 }
      default {
        if ($argument.StartsWith('-')) { Show-Usage; return 2 }
        $root = $argument
      }
    }
    $index++
  }

  if ($script:LogPath) {
    try { New-Item -ItemType Directory -Force -Path ([System.IO.Path]::GetDirectoryName($script:LogPath)) | Out-Null } catch { }
    Write-SweepLine "start`t$([DateTimeOffset]::UtcNow.ToString('o'))`tmode=$(if ($apply) { 'apply' } else { 'dry-run' })"
  }
  if (-not (Test-Path -LiteralPath $root -PathType Container)) {
    Write-SweepLine "The scan root does not exist: $root" -ToError
    return 1
  }
  $root = Get-NormalPath $root
  $worktrunk = Resolve-WorktrunkPath
  if (-not $worktrunk) {
    Write-SweepLine 'Worktrunk is not installed. On Windows install it with winget install max-sixty.worktrunk, which provides git-wt.' -ToError
    return 1
  }
  if (-not (Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
    Write-SweepLine 'git is not installed.' -ToError
    return 1
  }

  $script:Now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
  $script:Counts = @{ Repos = 0; Worktrees = 0; Old = 0; Ready = 0; Removed = 0; Kept = 0; Errors = 0; BranchReady = 0; BranchRemoved = 0 }
  $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($repository in Find-Repositories $root) {
    $common = Get-GitLine $repository @('rev-parse', '--path-format=absolute', '--git-common-dir')
    if (-not $common) { continue }
    if (-not $seen.Add((Get-NormalPath $common))) { continue }
    Invoke-RepositorySweep $repository $apply $staleDays $worktrunk
  }

  $c = $script:Counts
  Write-SweepLine "summary`trepos=$($c.Repos)`tworktrees=$($c.Worktrees)`told=$($c.Old)`tready=$($c.Ready)`tremoved=$($c.Removed)`tkept=$($c.Kept)`tbranches_ready=$($c.BranchReady)`tbranches_removed=$($c.BranchRemoved)`terrors=$($c.Errors)"
  return $(if ($c.Errors -eq 0) { 0 } else { 1 })
}

exit (Invoke-WorktreeSweep $args)
