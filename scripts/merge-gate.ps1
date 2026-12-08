# merge-gate.ps1 - the only path to a merge. Run it from origin/main:
#   git show origin/main:scripts/merge-gate.ps1 > $env:TEMP\merge-gate.ps1
#   pwsh -File $env:TEMP\merge-gate.ps1 -Pr <number> -Issue <number>
#
# Exit codes:
#   0  merged
#   1  error (missing configuration, gh or git failure)
#   2  back to the implementer (conflict with main, failing tests, stale OpenAPI file)
#   3  needs review (no valid approval for the current head, or contracts changed on main)
#   4  path rule: leave the pull request for a human
#   5  criticality mismatch: a crit:light task touches the API file or deletes a test

param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [Parameter(Mandatory = $true)][int]$Issue
)

$ErrorActionPreference = 'Stop'
$pathRulePatterns = @(
    'AGENTS.md', 'CLAUDE.md', '.claude/*', 'planning/kickoff/*', 'scripts/*', '.github/*',
    'Makefile', 'Dockerfile*', '*.config.*', 'tsconfig*.json', 'pytest.ini',
    'package.json', 'package-lock.json', 'pnpm-lock.yaml', 'yarn.lock', 'pom.xml',
    'build.gradle*', 'settings.gradle*', 'requirements*.txt', 'pyproject.toml', 'poetry.lock',
    'go.mod', 'go.sum', 'Cargo.toml', 'Cargo.lock', '*.csproj', 'Gemfile*', 'composer.json', 'composer.lock'
)

function Stop-Gate([int]$Code, [string]$Message) {
    Write-Host "merge-gate: $Message"
    exit $Code
}

function Get-CodeBlock([string]$File, [string]$Heading) {
    $lines = Get-Content -Path $File -Encoding UTF8
    $start = [array]::IndexOf($lines, $Heading)
    if ($start -lt 0) { return $null }
    $open = $null
    for ($i = $start + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].StartsWith('## ')) { break }
        if ($null -eq $open) {
            if ($lines[$i].StartsWith('```')) { $open = $i + 1 }
        } elseif ($lines[$i].StartsWith('```')) {
            return ($lines[$open..($i - 1)] -join ' && ').Trim()
        }
    }
    return $null
}

function Invoke-Shell([string]$Command) {
    & cmd /c $Command
    return $LASTEXITCODE
}

$repo = gh repo view --json nameWithOwner --jq .nameWithOwner
$prInfo = gh pr view $Pr --json headRefName,headRefOid,comments | ConvertFrom-Json
$branch = $prInfo.headRefName

$verdicts = @()
foreach ($c in $prInfo.comments) {
    $m = [regex]::Match($c.body, '<!-- verdict v1 sha=([0-9a-f]{40}) result=(APPROVED|CHANGES_REQUESTED) -->')
    if ($m.Success) { $verdicts += [pscustomobject]@{ Sha = $m.Groups[1].Value; Result = $m.Groups[2].Value } }
}
if ($verdicts.Count -eq 0) { Stop-Gate 3 'no verdict marker on the pull request' }
$last = $verdicts[-1]
if ($last.Result -ne 'APPROVED') { Stop-Gate 3 'latest verdict is CHANGES_REQUESTED' }
$verdictSha = $last.Sha

$testCommand = Get-CodeBlock 'planning/DEV_ENV.md' '## Tests'
if (-not $testCommand) { Stop-Gate 1 'no test command in planning/DEV_ENV.md (Tests section). Merging is disabled until it is defined.' }
$openApiCommand = Get-CodeBlock 'planning/DEV_ENV.md' '## OpenAPI'
$openApiFile = 'apps/api/openapi.json'

git fetch origin --prune | Out-Null
git fetch origin $branch | Out-Null
$tmp = Join-Path $env:TEMP "merge-gate-$Pr"
if (Test-Path $tmp) { git worktree remove --force $tmp | Out-Null }
git worktree add -B $branch $tmp "origin/$branch" | Out-Null

Push-Location $tmp
try {
    $head = (git rev-parse HEAD).Trim()
    $updated = $false

    if ($head -ne $verdictSha) {
        $parents = (git rev-list --parents -n 1 HEAD).Trim().Split(' ')
        $validMerge = ($parents.Count -eq 3) -and ($parents[1] -eq $verdictSha)
        if (-not $validMerge) { Stop-Gate 3 'the approval does not cover the current head' }
    }

    $contractChanges = git log --format=%H "$verdictSha..origin/main" -- planning/contracts/
    if ($contractChanges) { Stop-Gate 3 'planning/contracts/ changed on main after the approved commit' }

    git merge-base --is-ancestor origin/main HEAD
    if ($LASTEXITCODE -ne 0) {
        git merge --no-edit origin/main | Out-Null
        if ($LASTEXITCODE -ne 0) {
            git merge --abort | Out-Null
            Stop-Gate 2 'conflicts with main: send the task back to the implementer'
        }
        $updated = $true
        $newParents = (git rev-list --parents -n 1 HEAD).Trim().Split(' ')
        if ($newParents[1] -ne $verdictSha) { Stop-Gate 3 'the update changed a head that was not approved' }
    }

    if ((Invoke-Shell $testCommand) -ne 0) { Stop-Gate 2 'tests fail on the updated head' }

    if ($openApiCommand) {
        if ((Invoke-Shell $openApiCommand) -ne 0) { Stop-Gate 1 'the OpenAPI command failed' }
        git diff --exit-code -- $openApiFile | Out-Null
        if ($LASTEXITCODE -ne 0) { Stop-Gate 2 "$openApiFile is stale: regenerate and commit it" }
    }

    $changed = gh pr diff $Pr --name-only
    foreach ($file in $changed) {
        $leaf = Split-Path -Leaf $file
        foreach ($pattern in $pathRulePatterns) {
            if (($file -like $pattern) -or ($leaf -like $pattern)) {
                Stop-Gate 4 "path rule applies to ${file}: leave the pull request for a human"
            }
        }
    }

    $labels = (gh issue view $Issue --json labels | ConvertFrom-Json).labels.name
    if ($labels -contains 'crit:light') {
        $touchesApi = $changed -contains $openApiFile
        $deletedTests = git diff --name-status "origin/main...HEAD" | Where-Object { $_ -match '^D\s+.*(test|spec)' }
        if ($touchesApi -or $deletedTests) { Stop-Gate 5 'LIGHT task touches the API file or deletes tests: reclassify to STANDARD' }
    }

    if ($updated) { git push origin "HEAD:refs/heads/$branch" | Out-Null }
    $finalHead = (git rev-parse HEAD).Trim()
} finally {
    Pop-Location
    git worktree remove --force $tmp | Out-Null
}

gh pr merge $Pr --squash --match-head-commit $finalHead
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'gh pr merge failed' }
Write-Host "merge-gate: merged PR $Pr ($repo)"
exit 0
