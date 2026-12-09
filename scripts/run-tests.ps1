# run-tests.ps1 - runs the test command of planning/DEV_ENV.md the way the merge gate does
# (cmd /c, from the repository root, several lines joined with &&).
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/run-tests.ps1

$ErrorActionPreference = 'Continue'
$root = "$(git rev-parse --show-toplevel)".Trim()
$lines = @([System.IO.File]::ReadAllLines((Join-Path $root 'planning/DEV_ENV.md')))

$start = [array]::IndexOf($lines, '## Tests')
$open = -1
$command = $null
for ($i = $start + 1; $start -ge 0 -and $i -lt $lines.Count; $i++) {
    if ($lines[$i].StartsWith('## ')) { break }
    if ($open -lt 0) {
        if ($lines[$i].StartsWith('```')) { $open = $i + 1 }
    } elseif ($lines[$i].StartsWith('```')) {
        if ($i -gt $open) { $command = ($lines[$open..($i - 1)] -join ' && ').Trim() }
        break
    }
}
if (-not $command -or $command -match '(^|&& )<[^>]*>( &&|$)') { Write-Host 'run-tests: no test command in planning/DEV_ENV.md'; Write-Host 'run-tests: exit=1'; exit 1 }

Push-Location $root
try { & cmd /c $command | Out-Host; $code = $LASTEXITCODE } finally { Pop-Location }
Write-Host "run-tests: exit=$code"
exit $code
