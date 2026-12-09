# merge-gate.ps1 - the only path to a merge. Do not run this file directly: run the launcher,
# which copies this file from origin/main and runs the copy:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/gate.ps1 -Pr <number> -Issue <number>
#
# Exit codes:
#   0  merged
#   1  error (missing configuration, git or gh failure, PR or issue not in the expected state)
#   2  back to the implementer (conflict with main, failing tests, stale OpenAPI file)
#   3  needs review (no valid approval for the current head, or contracts changed on main)
#   4  path rule: tier 1 path, or a failed tier 2 check; leave the pull request for a human
#   5  criticality mismatch: a crit:light task touches the API file or deletes tests,
#      or a task that is not crit:critical touches a tier 2 path
#
# Codes 2 to 5 are also written to the pull request as <!-- gate v1 exit=N --> comments,
# so the orchestrator reads the outcome from GitHub instead of from memory.

param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [Parameter(Mandatory = $true)][int]$Issue
)

$ErrorActionPreference = 'Stop'
# Tier 1: the rules of the game, the gate itself, and anything that runs on the gate's machine. Always a person.
$tier1Patterns = @(
    'AGENTS.md', 'CLAUDE.md', '.claude/*', 'planning/kickoff/*', 'scripts/*', '.github/*',
    'planning/DEV_ENV.md', 'planning/ARCHITECTURE.md',
    '.gitattributes', '.npmrc', 'pnpm-workspace.yaml', 'Makefile', 'Dockerfile*', 'docker-compose*',
    'npm-shrinkwrap.json', 'pnpm-lock.yaml', 'yarn.lock', 'bun.lock*', '.pnpmfile.cjs', '.yarnrc*', '.yarn/*', 'bunfig.toml',
    'pom.xml', 'build.gradle*', 'settings.gradle*', 'gradlew*', 'gradle.properties',
    'requirements*.txt', 'pyproject.toml', 'poetry.lock', 'uv.lock', 'Pipfile*',
    'go.mod', 'go.sum', 'Cargo.toml', 'Cargo.lock', '*.csproj', 'Gemfile*', 'composer.json', 'composer.lock'
)
# Tier 2: merged automatically only for crit:critical tasks, after the extra checks below.
$testConfigPatterns = @('.babelrc*', 'setup.cfg', 'tox.ini', 'conftest.py', '*.config.*', 'tsconfig*.json', 'pytest.ini')
$npmManifest = 'package.json'
$npmLock = 'package-lock.json'
$npmRegistry = 'https://registry.npmjs.org/'
# package.json fields that change what gets installed or run, other than the dependency lists.
$npmGuardedFields = @('scripts', 'overrides', 'resolutions', 'pnpm', 'workspaces', 'bundledDependencies', 'bundleDependencies', 'packageManager')
$decisionsFile = 'planning/coordination/decisions.md'

# gh output is decoded with the console encoding; UTF-8 keeps issue body hashes stable.
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$tmp = Join-Path $env:TEMP "merge-gate-$Pr"

# In Windows PowerShell 5.1, '2>$null' on a native command throws when ErrorActionPreference is Stop,
# so functions that expect git to fail set it to Continue locally.
function Remove-Worktree {
    $ErrorActionPreference = 'Continue'
    if (Test-Path $tmp) { git worktree remove --force $tmp 2>$null | Out-Null }
}

function Get-FileAt([string]$Ref, [string]$Path) {
    $ErrorActionPreference = 'Continue'
    $text = git show "${Ref}:$Path" 2>$null
    if ($LASTEXITCODE -ne 0) { return $null }
    return ($text -join "`n")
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

function Test-Match([string]$File, [string[]]$Patterns) {
    $leaf = Split-Path -Leaf $File
    foreach ($pattern in $Patterns) {
        if (($File -like $pattern) -or ($leaf -like $pattern)) { return $true }
    }
    return $false
}

function Get-JsonAt([string]$Ref, [string]$Path) {
    $text = Get-FileAt $Ref $Path
    if ($null -eq $text) { return [pscustomobject]@{} }
    try { return $text | ConvertFrom-Json } catch { Stop-Gate 4 "${Path} is not valid JSON: leave it for a human" }
}

function Get-BodyHash([string]$Body) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Body)
    $hash = [Security.Cryptography.SHA256]::Create().ComputeHash($bytes)
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLower()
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
if ($closes.Count -ne 1 -or $closes[0] -ne $Issue) { Stop-Gate 1 "PR $Pr must close exactly issue #$Issue" }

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

# Compare against the merge base, so commits that reached main after the branch was cut do not count as the PR's changes.
$base = (git merge-base "origin/main" "origin/$branch").Trim()
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'cannot find the merge base with main' }
$changed = @(git diff --no-renames --name-only $base "origin/$branch")
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'cannot list changed files' }

$tier2 = @()
foreach ($file in $changed) {
    if (Test-Match $file $tier1Patterns) { Stop-Gate 4 "path rule (tier 1) applies to ${file}: leave the pull request for a human" }
    if ($file -like 'planning/coordination/*' -and $file -ne $decisionsFile) { Stop-Gate 4 "path rule (tier 1) applies to ${file}: leave the pull request for a human" }
    if (($file -like 'planning/contracts/*') -or ($file -eq $decisionsFile) -or (Test-Match $file $testConfigPatterns) -or
        ((Split-Path -Leaf $file) -eq $npmManifest) -or ((Split-Path -Leaf $file) -eq $npmLock)) { $tier2 += $file }
}

if ($tier2.Count -gt 0) {
    if ($crit -ne 'crit:critical') { Stop-Gate 5 "tier 2 paths ($($tier2 -join ', ')) need a crit:critical task: reclassify" }

    # decisions.md is append-only: the branch version must start with the whole base version.
    if ($tier2 -contains $decisionsFile) {
        $before = "$(Get-FileAt $base $decisionsFile)".TrimEnd()
        $after = "$(Get-FileAt "origin/$branch" $decisionsFile)"
        if (-not $after.StartsWith($before)) { Stop-Gate 4 "$decisionsFile changes existing lines: leave the pull request for a human" }
    }

    # Contracts: only a CONTRACT issue, and its body (the text the owner approved) must not have changed since the claim.
    if (@($tier2 | Where-Object { $_ -like 'planning/contracts/*' }).Count -gt 0) {
        $issueInfo = gh issue view $Issue --json title,body,comments | ConvertFrom-Json
        if ($issueInfo.title -notmatch '^\[CONTRACT\]') { Stop-Gate 4 'planning/contracts/ changed by an issue that is not [CONTRACT]: leave it for a human' }
        $claimHash = $null
        $claimPattern = '<!-- claim v1 branch=' + [regex]::Escape($branch) + ' body-sha256=([0-9a-f]{64}) -->'
        foreach ($c in $issueInfo.comments) {
            if ($c.author.login -ne $me) { continue }
            $m = [regex]::Match($c.body, $claimPattern)
            if ($m.Success) { $claimHash = $m.Groups[1].Value }
        }
        if (-not $claimHash) { Stop-Gate 4 'contract change without a body hash in the claim comment: leave it for a human' }
        if ((Get-BodyHash $issueInfo.body) -ne $claimHash) { Stop-Gate 4 'the issue body changed after the claim: leave the contract change for a human' }
    }

    # npm: every added or changed direct dependency must be approved in ARCHITECTURE.md on main.
    $manifests = @($tier2 | Where-Object { (Split-Path -Leaf $_) -eq $npmManifest })
    foreach ($lock in @($tier2 | Where-Object { (Split-Path -Leaf $_) -eq $npmLock })) {
        $folder = Split-Path -Parent $lock
        $ownManifest = if ($folder) { "$folder/$npmManifest" -replace '\\', '/' } else { $npmManifest }
        if ($manifests -notcontains $ownManifest) { Stop-Gate 4 "${lock} changed without ${ownManifest}: leave it for a human" }
        $lockJson = Get-JsonAt "origin/$branch" $lock
        if ($lockJson.packages) {
            foreach ($entry in $lockJson.packages.PSObject.Properties) {
                $resolved = $entry.Value.resolved
                if ($resolved -and -not $resolved.StartsWith($npmRegistry)) { Stop-Gate 4 "${lock}: $($entry.Name) resolves outside the registry ($resolved)" }
            }
        }
    }
    if ($manifests.Count -gt 0) {
        $architecture = @("$(Get-FileAt 'origin/main' 'planning/ARCHITECTURE.md')" -split "`n" | ForEach-Object { $_.TrimEnd("`r") })
        $approved = @()
        $inList = $false
        foreach ($line in $architecture) {
            if ($line -eq '## Approved dependencies') { $inList = $true; continue }
            if ($inList -and $line.StartsWith('## ')) { break }
            if ($inList -and $line -match '^- `?([^`\s_][^`\s]*)`?') { $approved += $Matches[1] }
        }
        foreach ($manifest in $manifests) {
            $old = Get-JsonAt $base $manifest
            $new = Get-JsonAt "origin/$branch" $manifest
            foreach ($field in $npmGuardedFields) {
                if (($old.$field | ConvertTo-Json -Compress -Depth 20) -ne ($new.$field | ConvertTo-Json -Compress -Depth 20)) {
                    Stop-Gate 4 "${manifest}: the $field field changed: leave it for a human"
                }
            }
            foreach ($section in 'dependencies', 'devDependencies', 'optionalDependencies', 'peerDependencies') {
                if (-not $new.$section) { continue }
                foreach ($dep in $new.$section.PSObject.Properties) {
                    $before = if ($old.$section) { $old.$section.($dep.Name) } else { $null }
                    if ($before -eq $dep.Value) { continue }
                    if ($approved -notcontains $dep.Name) { Stop-Gate 4 "${manifest}: dependency $($dep.Name) is not approved in planning/ARCHITECTURE.md" }
                    if ($dep.Value -match '[:/]') { Stop-Gate 4 "${manifest}: dependency $($dep.Name) does not come from the registry ($($dep.Value))" }
                }
            }
        }
    }
}

if ($crit -eq 'crit:light') {
    $statuses = @(git diff --no-renames --name-status $base "origin/$branch")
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
        # Commits after the approved one are accepted only if each is a clean merge with main:
        # a merge of two parents whose tree is exactly what git produces from them.
        git merge-base --is-ancestor $verdictSha HEAD
        if ($LASTEXITCODE -ne 0) { Stop-Gate 3 'the approval does not cover the current head' }
        foreach ($commit in @(git rev-list HEAD --not $verdictSha origin/main)) {
            $parents = (git rev-list --parents -n 1 $commit).Trim().Split(' ')
            if ($parents.Count -ne 3) { Stop-Gate 3 'the approval does not cover the current head' }
            $expectedTree = (git merge-tree --write-tree $parents[1] $parents[2] | Select-Object -First 1).Trim()
            $actualTree = (git rev-parse "$commit^{tree}").Trim()
            if ($expectedTree -ne $actualTree) { Stop-Gate 3 'a merge on the branch contains changes that were not in the approved commit' }
        }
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
        if ($newParents[1] -ne $head) { Stop-Gate 3 'the update changed a head that was not checked' }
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

# After a push GitHub recomputes mergeability for a few seconds; merging before that fails.
for ($attempt = 1; $attempt -le 30; $attempt++) {
    $state = gh pr view $Pr --json headRefOid,mergeable,baseRefName,closingIssuesReferences | ConvertFrom-Json
    # The pull request can be edited while the tests run: check its base and closing issue again.
    if ($state.baseRefName -ne 'main') { Stop-Gate 1 "PR $Pr no longer targets main" }
    $closesNow = @($state.closingIssuesReferences | ForEach-Object { $_.number })
    if ($closesNow.Count -ne 1 -or $closesNow[0] -ne $Issue) { Stop-Gate 1 "PR $Pr must close exactly issue #$Issue" }
    if ($state.headRefOid -eq $finalHead -and $state.mergeable -eq 'MERGEABLE') { break }
    if ($state.mergeable -eq 'CONFLICTING') { Stop-Gate 2 'GitHub reports conflicts with main: send the task back to the implementer' }
    Start-Sleep -Seconds 2
}
gh pr merge $Pr --squash --delete-branch --match-head-commit $finalHead
if ($LASTEXITCODE -ne 0) { Stop-Gate 1 'gh pr merge failed' }
Write-Host "merge-gate: merged PR $Pr"
exit 0
