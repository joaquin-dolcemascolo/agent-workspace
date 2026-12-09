# merge-gate.ps1 - the only path to a merge. Run it from a copy of origin/main:
#   git fetch origin
#   git show origin/main:scripts/merge-gate.ps1 > $env:TEMP\merge-gate.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\merge-gate.ps1 -Pr <number> -Issue <number>
#
# Exit codes:
#   0  merged
#   1  error (missing configuration, git or gh failure, PR or issue not in the expected state)
#   2  back to the implementer (conflict with main, failing tests, stale OpenAPI file)
#   3  needs review (no valid approval for the current head, or contracts changed on main)
#   4  path rule: leave the pull request for a human
#   5  criticality mismatch: a crit:light task touches the API file or deletes tests
#
# Codes 2 to 5 are also written to the pull request as <!-- gate v1 exit=N --> comments,
# so the orchestrator reads the outcome from GitHub instead of from memory.

param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [Parameter(Mandatory = $true)][int]$Issue
)

$ErrorActionPreference = 'Stop'
$pathRulePatterns = @(
    'AGENTS.md', 'CLAUDE.md', '.claude/*', 'planning/kickoff/*', 'planning/contracts/*',
    'planning/DEV_ENV.md', 'planning/ARCHITECTURE.md', 'planning/coordination/*', 'scripts/*', '.github/*',
    '.gitattributes', '.npmrc', '.babelrc*', 'setup.cfg', 'tox.ini', 'conftest.py',
    'Makefile', 'Dockerfile*', 'docker-compose*', '*.config.*', 'tsconfig*.json', 'pytest.ini',
    'package.json', 'package-lock.json', 'pnpm-lock.yaml', 'pnpm-workspace.yaml', 'yarn.lock', 'bun.lock*',
    'pom.xml', 'build.gradle*', 'settings.gradle*', 'gradlew*', 'gradle.properties',
    'requirements*.txt', 'pyproject.toml', 'poetry.lock', 'uv.lock', 'Pipfile*',
    'go.mod', 'go.sum', 'Cargo.toml', 'Cargo.lock', '*.csproj', 'Gemfile*', 'composer.json', 'composer.lock'
)

$tmp = Join-Path $env:TEMP "merge-gate-$Pr"

function Remove-Worktree {
    if (Test-Path $tmp) { git worktree remove --force $tmp 2>$null | Out-Null }
}

function Stop-Gate([int]$Code, [string]$Message) {
    Write-Host "merge-gate: $Message"
    if ($Code -ge 2 -and $Code -le 5) {
        try { gh pr comment $Pr --body "<!-- gate v1 exit=$Code -->`n$Message" | Out-Null } catch { }
    }
    Remove-Worktree
    exit $Code
}

function Invoke-Git {
    git @args | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-Gate 1 "git $($args -join ' ') failed" }
}

function Get-CodeBlock([string[]]$Lines, [string]$Heading) {
    $start = [array]::IndexOf($Lines, $Heading)
    if ($start -lt 0) { return $null }
    $open = -1
    for ($i = $start + 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].StartsWith('## ')) { break }
        if ($open -lt 0) {
            if ($Lines[$i].StartsWith('```')) { $open = $i + 1 }
        } elseif ($Lines[$i].StartsWith('```')) {
            if ($i -eq $open) { return $null }
            return ($Lines[$open..($i - 1)] -join ' && ').Trim()
        }
    }
    return $null
}

function Invoke-Shell([string]$Command) {
    & cmd /c $Command | Out-Host
    return $LASTEXITCODE
}

# 1. Read the project state from GitHub and from origin, never from the working tree.
Invoke-Git fetch origin --prune
$me = gh api user --jq .login
$prInfo = gh pr view $Pr --json state,baseRefName,isCrossRepository,isDraft,headRefName,comments,closingIssuesReferences | ConvertFrom-Json
if ($prInfo.state -ne 'OPEN') { Stop-Gate 1 "PR $Pr is not open" }
if ($prInfo.baseRefName -ne 'main') { Stop-Gate 1 "PR $Pr does not target main" }
if ($prInfo.isCrossRepository) { Stop-Gate 1 "PR $Pr comes from a fork" }
if ($prInfo.isDraft) { Stop-Gate 1 "PR $Pr is a draft" }
$closes = @($prInfo.closingIssuesReferences | ForEach-Object { $_.number })
if ($closes -notcontains $Issue) { Stop-Gate 1 "PR $Pr does not close issue #$Issue" }

$frozen = gh issue list --search 'Freeze in:title state:open' --json number --jq '.[].number'
if ($frozen) { Stop-Gate 1 'merges are frozen (open Freeze issue)' }

$labels = @((gh issue view $Issue --json labels | ConvertFrom-Json).labels | ForEach-Object { $_.name })
$critLabels = @($labels | Where-Object { $_ -like 'crit:*' })
if ($critLabels.Count -ne 1) { Stop-Gate 1 "issue #$Issue must have exactly one crit:* label" }
$crit = $critLabels[0]
$branch = $prInfo.headRefName

# 2. Verdict: only comments written by the same account as this gate count.
$verdicts = @()
foreach ($c in $prInfo.comments) {
    if ($c.author.login -ne $me) { continue }
    $m = [regex]::Match($c.body, '<!-- verdict v1 sha=([0-9a-f]{40}) result=(APPROVED|CHANGES_REQUESTED|LIGHT_OK) -->')
    if ($m.Success) { $verdicts += [pscustomobject]@{ Sha = $m.Groups[1].Value; Result = $m.Groups[2].Value } }
}
if ($verdicts.Count -eq 0) { Stop-Gate 3 'no verdict marker on the pull request' }
$last = $verdicts[-1]
if ($last.Result -eq 'LIGHT_OK' -and $crit -ne 'crit:light') { Stop-Gate 3 'LIGHT_OK is only valid for crit:light' }
if ($last.Result -eq 'CHANGES_REQUESTED') { Stop-Gate 3 'latest verdict is CHANGES_REQUESTED' }
if ($last.Result -eq 'APPROVED' -and $crit -eq 'crit:light') { Stop-Gate 3 'crit:light tasks use LIGHT_OK, not APPROVED' }
$verdictSha = $last.Sha

# 3. Checks that need no code from the pull request: path rule and LIGHT limits.
$devEnv = git show "origin/main:planning/DEV_ENV.md"
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'cannot read planning/DEV_ENV.md from origin/main' }
$devEnvLines = @($devEnv -split "`n" | ForEach-Object { $_.TrimEnd("`r") })
$testCommand = Get-CodeBlock $devEnvLines '## Tests'
# The template ships placeholders such as <test command>: treat them as not defined.
$placeholder = '(^|&& )<[^>]*>( &&|$)'
if ($testCommand -match $placeholder) { $testCommand = $null }
if (-not $testCommand) { Stop-Gate 1 'no test command in planning/DEV_ENV.md (Tests section). Merging is disabled until it is defined.' }
$openApiCommand = Get-CodeBlock $devEnvLines '## OpenAPI'
if ($openApiCommand -match $placeholder) { $openApiCommand = $null }
$openApiFile = 'apps/api/openapi.json'

$changed = @(git diff --no-renames --name-only "origin/main" "origin/$branch")
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'cannot list changed files' }
foreach ($file in $changed) {
    $leaf = Split-Path -Leaf $file
    foreach ($pattern in $pathRulePatterns) {
        if (($file -like $pattern) -or ($leaf -like $pattern)) {
            Stop-Gate 4 "path rule applies to ${file}: leave the pull request for a human"
        }
    }
}

if ($crit -eq 'crit:light') {
    $statuses = @(git diff --no-renames --name-status "origin/main" "origin/$branch")
    $deletedTests = @($statuses | Where-Object { $_ -match '^D\s+.*(test|spec)' })
    if (($changed -contains $openApiFile) -or $deletedTests.Count -gt 0) {
        Stop-Gate 5 'LIGHT task touches the API file or deletes tests: reclassify to STANDARD'
    }
}

# 4. Work in a detached worktree, so a branch checked out elsewhere does not block the gate.
Remove-Worktree
Invoke-Git fetch origin $branch
Invoke-Git worktree add --detach $tmp "origin/$branch"

Push-Location $tmp
try {
    $head = (git rev-parse HEAD).Trim()
    $updated = $false

    if ($head -ne $verdictSha) {
        # A merge head is accepted only if git would produce exactly that tree from the approved commit and main.
        $parents = (git rev-list --parents -n 1 HEAD).Trim().Split(' ')
        if ($parents.Count -ne 3) { Stop-Gate 3 'the approval does not cover the current head' }
        if ($parents[1] -ne $verdictSha) { Stop-Gate 3 'the approval does not cover the current head' }
        git merge-base --is-ancestor $parents[2] origin/main
        if ($LASTEXITCODE -ne 0) { Stop-Gate 3 'the merge head brings in commits that are not on main' }
        $expectedTree = (git merge-tree --write-tree $parents[1] $parents[2] | Select-Object -First 1).Trim()
        $actualTree = (git rev-parse "HEAD^{tree}").Trim()
        if ($expectedTree -ne $actualTree) { Stop-Gate 3 'the merge head contains changes that were not in the approved commit' }
    }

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

    $contractChanges = git log --format=%H "$verdictSha..origin/main" -- planning/contracts/
    if ($contractChanges) {
        if ($updated) { Invoke-Git push origin "HEAD:refs/heads/$branch" }
        Stop-Gate 3 'planning/contracts/ changed on main after the approved commit: the updated head needs a new review'
    }

    if ((Invoke-Shell $testCommand) -ne 0) { Stop-Gate 2 'tests fail on the updated head' }

    if ($openApiCommand) {
        if ((Invoke-Shell $openApiCommand) -ne 0) { Stop-Gate 1 'the OpenAPI command failed' }
        git diff --exit-code -- $openApiFile | Out-Null
        if ($LASTEXITCODE -ne 0) { Stop-Gate 2 "$openApiFile is stale: regenerate and commit it" }
    }

    if ($updated) { Invoke-Git push origin "HEAD:refs/heads/$branch" }
    $finalHead = (git rev-parse HEAD).Trim()
} finally {
    Pop-Location
    Remove-Worktree
}

gh pr merge $Pr --squash --match-head-commit $finalHead
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'gh pr merge failed' }
Write-Host "merge-gate: merged PR $Pr"
exit 0
