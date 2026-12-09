# claim.ps1 - claims a task: creates its branch, posts the claim comment, sets the status.
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/claim.ps1 -Issue <number> -Session <id> [-Fix]
# Exit codes: 0 claimed, 10 already taken (skip the task), 1 any other error (stop and report).

param(
    [Parameter(Mandatory = $true)][int]$Issue,
    [Parameter(Mandatory = $true)][string]$Session,
    [switch]$Fix
)

$ErrorActionPreference = 'Continue'
# gh output is decoded with the console encoding; UTF-8 keeps the body hash equal to the gate's.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
function Stop-Script([int]$Code, [string]$Message) { Write-Host "claim: $Message"; Write-Host "claim: exit=$Code"; exit $Code }

$repo = "$(gh repo view --json nameWithOwner --jq .nameWithOwner)".Trim()
$branch = $(if ($Fix) { 'fix' } else { 'feature' }) + "/PRJ-$Issue"
git fetch -q origin main 2>$null
if ($LASTEXITCODE -ne 0) { Stop-Script 1 'git fetch failed' }
$sha = "$(git rev-parse origin/main)".Trim()

# Creating a ref is atomic: if two sessions race, only one succeeds.
$created = gh api "repos/$repo/git/refs" -f "ref=refs/heads/$branch" -f "sha=$sha" 2>&1
if ($LASTEXITCODE -ne 0) {
    gh api "repos/$repo/branches/$branch" --silent 2>$null
    if ($LASTEXITCODE -eq 0) { Stop-Script 10 "$branch already exists: the task is taken" }
    Stop-Script 1 "cannot create ${branch}: $created"
}

$body = (gh issue view $Issue --json body | ConvertFrom-Json).body
$bytes = [Text.Encoding]::UTF8.GetBytes($body)
$hash = ([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) -replace '-', '').ToLower()
gh issue comment $Issue --body "<!-- claim v1 branch=$branch body-sha256=$hash -->`nSession: $Session" | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Script 1 'cannot post the claim comment' }

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'set-status.ps1') -Issue $Issue -Status 'In progress' | Out-Host
if ($LASTEXITCODE -ne 0) { Stop-Script 1 'branch and comment created, but the status was not set' }
Write-Host "claim: #$Issue claimed on $branch"
Write-Host "claim: exit=0"
exit 0
