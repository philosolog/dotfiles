# Copy changed home files into adesktop/, commit and push. Nothing is committed or pushed if the secret scan fails.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$source = Join-Path $repo 'adesktop'

if ((git -C $repo symbolic-ref -q --short HEAD) -ne 'main') { throw "$repo is not on main. Nothing was synced." }
if (git -C $repo ls-files --unmerged) { throw "$repo has unresolved conflicts. Nothing was synced." }
# re-add below would overwrite these.
if (git -C $repo status --porcelain -- adesktop) { throw "Commit or discard the changes in $source first. Nothing was synced." }

& "$PSScriptRoot\refresh-winget.ps1"

# Column 1 is set only when the home file itself changed. A bare re-add would also revert
# repo edits that were never applied here.
$status = chezmoi --source $source status --include=files --path-style=absolute
if ($LASTEXITCODE) { throw 'chezmoi status failed' }
foreach ($line in $status) {
    if ($line -match '^[AM]M (.+)$') {
        chezmoi --source $source re-add $Matches[1]
        if ($LASTEXITCODE) { throw "chezmoi re-add failed for $($Matches[1])" }
    }
}

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\scan-secrets.ps1"
if ($LASTEXITCODE) { throw "Not committing. Clean the home file, run 'git -C $repo checkout adesktop', then sync again." }

git -C $repo add adesktop
git -C $repo diff --cached --quiet -- adesktop
if ($LASTEXITCODE) {
    git -C $repo commit -m 'Update adesktop recovery state' -- adesktop
    if ($LASTEXITCODE) { throw 'Commit failed.' }
}
git -C $repo pull --rebase --autostash
if ($LASTEXITCODE) {
    git -C $repo rebase --abort
    throw 'Pull failed. Local commits are kept on main and were not pushed.'
}
if ([int](git -C $repo rev-list --count '@{upstream}..HEAD')) {
    # Also set by the bootstrap. Set here too so that a push never skips the scan.
    git -C $repo -c core.hooksPath=scripts/hooks push
    if ($LASTEXITCODE) { throw 'Push failed.' }
}

$status = chezmoi --source $source status --include=files --path-style=absolute
if ($status) {
    $status
    Write-Host "Synced, but the files above still differ. 'chezmoi apply <file>' takes the repo version, 'chezmoi re-add <file>' keeps the home version."
    exit 1
}
