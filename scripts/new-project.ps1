param(
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $true)][string]$Prefix,
    [Parameter(Mandatory = $true)][string]$Owner,
    [string]$Template = 'agent-workspace',
    [string]$Destination = (Get-Location).Path
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI (gh) is required and must be authenticated.' }
if ($Prefix -cnotmatch '^[A-Z]{2,5}$') { throw 'Prefix must be 2 to 5 uppercase letters, for example MYA.' }

$target = Join-Path $Destination $Name
if (Test-Path $target) { throw "Already exists: $target" }

# 1. Create a private repository from the template and clone it
Push-Location $Destination
try {
    gh repo create "$Owner/$Name" --template "$Owner/$Template" --private --clone
    if ($LASTEXITCODE -ne 0) { throw 'gh repo create failed.' }
} finally {
    Pop-Location
}

Push-Location $target
try {
    # 2. Commit as the GitHub noreply address, never the machine's global identity
    $login = gh api user --jq .login
    $id = gh api user --jq .id
    if (-not $login -or -not $id) { throw 'Could not read the GitHub user.' }
    git config user.name $login
    git config user.email "$id+$login@users.noreply.github.com"

    # 3. Replace the PRJ placeholder and the project name in text files (UTF-8 without BOM)
    $utf8 = New-Object System.Text.UTF8Encoding $false
    Get-ChildItem -Recurse -File -Force |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.Extension -in '.md', '.csv', '.ps1' } |
        ForEach-Object {
            $content = [System.IO.File]::ReadAllText($_.FullName, $utf8)
            $new = ($content -creplace '\bPRJ\b', $Prefix) -creplace '<project-name>', $Name
            if ($new -cne $content) { [System.IO.File]::WriteAllText($_.FullName, $new, $utf8) }
        }

    # 4. The bootstrap script is not needed inside the project
    Remove-Item -LiteralPath (Join-Path $target 'scripts\new-project.ps1') -Force

    # 5. Initial commit and push
    git add -A
    if (git status --porcelain) {
        git commit -m "chore: initialize $Name from agent-workspace"
        git push -u origin HEAD
        if ($LASTEXITCODE -ne 0) { throw 'git push failed.' }
    }
} finally {
    Pop-Location
}

Write-Host "Project created at $target"
