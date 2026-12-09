# gate.ps1 - runs the merge gate from origin/main. This is the command agents use:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/gate.ps1 -Pr <number> -Issue <number>
# It refuses to run if this launcher differs from origin/main, then copies
# origin/main:scripts/merge-gate.ps1 to a temporary file and runs it. Exit codes are the gate's.

param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [Parameter(Mandatory = $true)][int]$Issue
)

$ErrorActionPreference = 'Continue'
git fetch -q origin 2>$null
if ($LASTEXITCODE -ne 0) { Write-Host 'gate: git fetch failed'; Write-Host 'gate: exit=1'; exit 1 }

# git hash-object applies the same line-ending filters as a commit, so a clean copy matches.
$mine = "$(git hash-object $PSCommandPath)".Trim()
$expected = "$(git rev-parse origin/main:scripts/gate.ps1 2>$null)".Trim()
if ($mine -ne $expected) { Write-Host 'gate: this launcher differs from origin/main; update the working tree and retry'; Write-Host 'gate: exit=1'; exit 1 }

$gate = git show origin/main:scripts/merge-gate.ps1 2>$null
if ($LASTEXITCODE -ne 0) { Write-Host 'gate: cannot read scripts/merge-gate.ps1 from origin/main'; Write-Host 'gate: exit=1'; exit 1 }
$tmp = Join-Path $env:TEMP ('merge-gate-' + [guid]::NewGuid().ToString('N') + '.ps1')
[System.IO.File]::WriteAllText($tmp, ($gate -join "`r`n"), (New-Object System.Text.UTF8Encoding $false))
try {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tmp -Pr $Pr -Issue $Issue | Out-Host
    $code = $LASTEXITCODE
} finally {
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
}
Write-Host "gate: exit=$code"
exit $code
