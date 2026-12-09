# set-status.ps1 - sets the board Status of an issue, adding it to the board if needed.
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/set-status.ps1 -Issue <number> -Status "<name>"
# The board is the single open GitHub project linked to this repository.

param(
    [Parameter(Mandatory = $true)][int]$Issue,
    [Parameter(Mandatory = $true)][ValidateSet('Proposed', 'Todo', 'In progress', 'In review', 'Blocked', 'Done')][string]$Status
)

$ErrorActionPreference = 'Continue'
function Stop-Script([string]$Message) { Write-Host "set-status: $Message"; Write-Host "set-status: exit=1"; exit 1 }

$repo = gh repo view --json nameWithOwner,projectsV2 | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { Stop-Script 'gh repo view failed' }
$projects = @($repo.projectsV2.Nodes | Where-Object { -not $_.closed })
if ($projects.Count -ne 1) { Stop-Script "expected one open project linked to the repository, found $($projects.Count)" }
$project = $projects[0]
$owner = $repo.nameWithOwner.Split('/')[0]

$field = (gh project field-list $project.number --owner $owner --format json | ConvertFrom-Json).fields | Where-Object { $_.name -eq 'Status' }
$option = $field.options | Where-Object { $_.name -eq $Status }
if (-not $option) { Stop-Script "the board has no Status option '$Status'" }

$itemId = gh project item-add $project.number --owner $owner --url "https://github.com/$($repo.nameWithOwner)/issues/$Issue" --format json --jq .id
if ($LASTEXITCODE -ne 0 -or -not $itemId) { Stop-Script "cannot add issue #$Issue to the board" }
gh project item-edit --id $itemId --project-id $project.id --field-id $field.id --single-select-option-id $option.id | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Script 'gh project item-edit failed' }
Write-Host "set-status: #$Issue is now $Status"
Write-Host "set-status: exit=0"
exit 0
