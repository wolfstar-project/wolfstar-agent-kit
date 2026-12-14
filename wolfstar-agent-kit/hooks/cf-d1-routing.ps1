#Requires -Version 7.0
# Sends remote D1 queries through cf, which keeps its own login.
# The twin of cf-d1-routing.sh. The reason never names a database id, because
# the shell text cannot settle which config and environment the call reads.
. "$PSScriptRoot/check-config.ps1"
. "$PSScriptRoot/command-text.ps1"
if (Test-HookDisabled 'cf-d1-routing') { exit 0 }

$hookInput = Read-HookInput
$command = Get-HookField $hookInput 'tool_input', 'command'
if ($command -eq '') { $command = Get-HookField $hookInput 'tool_input', 'cmd' }
if ($command -eq '') { exit 0 }
if (-not ($command.Contains('\') -or $command.Contains('wrangler'))) { exit 0 }
# Without cf there is nothing to send the agent to.
if ($null -eq (Get-Command cf -CommandType Application -ErrorAction SilentlyContinue)) { exit 0 }
# An API token keeps wrangler signed in, so the call works as written.
if ($env:CLOUDFLARE_API_TOKEN) { exit 0 }
if ($command.Contains('CLOUDFLARE_API_TOKEN')) { exit 0 }
# Preview can select preview_database_id, so any --preview token keeps wrangler.
if ($command -cmatch '(^|[^A-Za-z0-9_-])--preview([^A-Za-z0-9_-]|$)') { exit 0 }

# Quoted spans drop out. A shell comment passes nothing to wrangler.
$code = (((ConvertTo-CommandCode $command) -split ';') | ForEach-Object { $_ -replace '(^|\s)#.*$', '' }) -join ';'
$leadItem = '[A-Za-z_][A-Za-z0-9_]*=\S*|env|command|exec|time|timeout\s+\S+|do|then|else|!'
$runner = '(pnpm(\s+-\S+(\s+[^-\s]\S*)?)*(\s+(exec|dlx))?|pnpx|npx(\s+-\S+)*|bunx|bun\s+x|yarn)\s+'
$callPattern = '^[\s(`]*((' + $leadItem + ')\s+)*(' + $runner + ')?(\S*/)?wrangler(@\S+)?\s+(\S+\s+)*d1\s+execute(\s|$)'

foreach ($call in ($code -split '[;|&]')) {
  if ($call -cnotmatch $callPattern) { continue }
  # Local queries need no login. cf d1 query has no --file, so files stay with wrangler.
  if ($call -cnotmatch '\s--remote(=true)?(\s|$)') { continue }
  if ($call -cnotmatch '\s--command(\s|=|$)') { continue }
  Write-HookDeny 'The wrangler login expires, and an agent cannot renew it. Query remote D1 with cf, which keeps its own login. Run: cf d1 query <database_id> -q --sql "<SQL>". Read database_id from the d1_databases entry in the wrangler config and environment this call uses. The output is one JSON result set per statement, as with wrangler --json. If you set CLOUDFLARE_API_TOKEN, wrangler works as written.'
  exit 0
}
exit 0
