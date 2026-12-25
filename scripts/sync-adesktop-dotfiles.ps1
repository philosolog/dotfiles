# Copy changed home files into adesktop/, show the changes, then commit and push them if you agree.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # as git and chezmoi write it
$repo = Split-Path $PSScriptRoot
$source = Join-Path $repo 'adesktop'

if ((git -C $repo symbolic-ref -q --short HEAD) -ne 'main') { throw "$repo is not on main. Nothing was synced." }
if (git -C $repo ls-files --unmerged) { throw "$repo has unresolved conflicts. Nothing was synced." }
foreach ($ref in 'MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD') {
    if (git -C $repo rev-parse -q --verify $ref) { throw "$repo has an unfinished merge, cherry-pick or revert. Nothing was synced." }
}
# re-add below can overwrite uncommitted edits, so keep a copy of them.
if (git -C $repo diff --name-only HEAD -- adesktop ':(exclude)adesktop/winget.txt') {
    git -C $repo stash store -m 'adesktop edits before sync' (git -C $repo stash create)
}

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
if ($LASTEXITCODE) { throw 'Not committed. Clean the file, then sync again.' }

git -C $repo add adesktop
git -C $repo diff --cached --quiet -- adesktop
if ($LASTEXITCODE) {
    # The scan knows secrets, not private names, so a person has to look.
    git -C $repo --no-pager diff --cached -- adesktop
    if ((Read-Host 'Publish these changes? (y/n)') -ne 'y') {
        git -C $repo reset -q -- adesktop
        throw 'Not committed. Edit the home file, or its copy in adesktop/, then sync again.'
    }
    git -C $repo commit -m 'Update adesktop recovery state' -- adesktop
    if ($LASTEXITCODE) { throw 'Commit failed.' }
}
git -C $repo pull --rebase --autostash
if ($LASTEXITCODE) {
    git -C $repo rebase --abort
    throw 'Pull failed. Local commits are kept on main and were not pushed.'
}
if ([int](git -C $repo rev-list --count '@{upstream}..HEAD')) {
    # The bootstrap installs the hook. Set here too, so that this push never skips the scan.
    git -C $repo -c core.hooksPath=scripts/hooks push
    if ($LASTEXITCODE) { throw 'Push failed.' }
}
if (git -C $repo ls-files --unmerged) { throw 'Your uncommitted edits conflict with the pulled changes. Resolve them; a copy is in git stash.' }

$status = chezmoi --source $source status --include=files --path-style=absolute
if ($LASTEXITCODE) { throw 'chezmoi status failed' }
if ($status) {
    $status
    Write-Host "Synced, but the files above still differ. 'chezmoi apply <file>' takes the repo version."
    Write-Host "'chezmoi re-add <file>' keeps the home version; for a template, edit its .tmpl file in adesktop/ instead."
    Write-Host "'chezmoi forget <file>' drops a file that you deleted on purpose."
    exit 1
}
