# post-verdict.ps1 - publishes a verdict marker on a pull request.
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/post-verdict.ps1 -Pr <number> -Sha <40-hex> -Result APPROVED|CHANGES_REQUESTED|LIGHT_OK [-NotesFile <path>]
# The SHA is the head read once before the review, never one read later.

param(
    [Parameter(Mandatory = $true)][int]$Pr,
    [Parameter(Mandatory = $true)][ValidatePattern('^[0-9a-f]{40}$')][string]$Sha,
    [Parameter(Mandatory = $true)][ValidateSet('APPROVED', 'CHANGES_REQUESTED', 'LIGHT_OK')][string]$Result,
    [string]$NotesFile
)

$ErrorActionPreference = 'Continue'
$notes = if ($NotesFile) { [System.IO.File]::ReadAllText($NotesFile) } else { '' }
# Windows PowerShell 5.1 strips embedded quotes from native arguments, so the body goes through a file.
$bodyFile = Join-Path $env:TEMP ('verdict-' + [guid]::NewGuid().ToString('N') + '.md')
[System.IO.File]::WriteAllText($bodyFile, "<!-- verdict v1 sha=$Sha result=$Result -->`n$notes", (New-Object System.Text.UTF8Encoding $false))
gh pr comment $Pr --body-file $bodyFile | Out-Null
$code = $LASTEXITCODE
Remove-Item -LiteralPath $bodyFile -Force
if ($code -ne 0) { Write-Host 'post-verdict: gh pr comment failed'; Write-Host 'post-verdict: exit=1'; exit 1 }
Write-Host "post-verdict: $Result for $Sha on PR $Pr"
# Delete the notes only after a successful post, so a failed one can be retried.
if ($NotesFile) { Remove-Item -LiteralPath $NotesFile -Force -ErrorAction SilentlyContinue }
Write-Host "post-verdict: exit=0"
exit 0
