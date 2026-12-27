# Copy changed home files into adesktop/, show the changes there and in shared/, then commit and push them if you agree.
# With -unattended, as the scheduled task runs it, publish without asking and report through notifications.
param([switch]$unattended)
$ErrorActionPreference = 'Stop'

function Send-Notification([string]$title, [string]$body) {
    if (-not $unattended) { return }
    $manager = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $xml = $manager::GetTemplateContent('ToastText02')
    $lines = $xml.GetElementsByTagName('text')
    [void]$lines.Item(0).AppendChild($xml.CreateTextNode($title))
    [void]$lines.Item(1).AppendChild($xml.CreateTextNode($body))
    # Windows shows notifications only for a registered app, so this uses PowerShell's own ID.
    $app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
    $manager::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
}
# Task Scheduler reports success even when this fails, so say it here.
trap { Send-Notification 'dotfiles sync failed' "$_ See ~\.local\state\dotfiles-sync.log"; break }

[Console]::OutputEncoding = [Text.Encoding]::UTF8 # as git and chezmoi write it
$repo = Split-Path $PSScriptRoot
$source = Join-Path $repo 'adesktop'
$folders = 'adesktop', 'shared'
$declined = Join-Path $repo '.git\adesktop-sync-declined'

if ($unattended) {
    # Fail instead of waiting for a sign-in that nobody sees.
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GCM_INTERACTIVE = 'never'
    if (Test-Path $declined) { throw 'You declined the last changes. Run the sync by hand to continue.' }
}
if ((git -C $repo symbolic-ref -q --short HEAD) -ne 'main') { throw "$repo is not on main. Nothing was synced." }
if (git -C $repo ls-files --unmerged) { throw "$repo has unresolved conflicts. Nothing was synced." }
foreach ($ref in 'MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD') {
    if (git -C $repo rev-parse -q --verify $ref) { throw "$repo has an unfinished merge, cherry-pick or revert. Nothing was synced." }
}
# re-add below can overwrite uncommitted edits, so keep a copy of them.
if (git -C $repo diff --name-only HEAD -- adesktop ':(exclude)adesktop/winget.txt') {
    $copy = git -C $repo stash create
    # A sync that keeps failing would otherwise add the same copy every day.
    if ((git -C $repo rev-parse -q --verify 'refs/stash^{tree}') -ne (git -C $repo rev-parse "$copy^{tree}")) {
        git -C $repo stash store -m 'adesktop edits before sync' $copy
    }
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

git -C $repo add $folders
git -C $repo diff --cached --quiet -- $folders
if ($LASTEXITCODE) {
    # The scan knows secrets, not private names, so a person should look when there is one.
    git -C $repo --no-pager diff --cached -- $folders
    if (-not $unattended -and (Read-Host 'Publish these changes? (y/n)') -ne 'y') {
        git -C $repo reset -q -- $folders
        Set-Content $declined '' # the scheduled task must not publish them either
        throw 'Not committed. Edit the home file, or its copy in adesktop/ or shared/, then sync again.'
    }
    git -C $repo commit -m 'Update adesktop recovery state' -- $folders
    if ($LASTEXITCODE) { throw 'Commit failed.' }
}
Remove-Item $declined -ErrorAction Ignore
git -C $repo pull --rebase --autostash
if ($LASTEXITCODE) {
    git -C $repo rebase --abort
    throw 'Pull failed. Local commits are kept on main and were not pushed.'
}
$before = git -C $repo rev-parse '@{upstream}'
if ([int](git -C $repo rev-list --count "$before..HEAD")) {
    # The bootstrap installs the hook. Set here too, so that this push never skips the scan.
    git -C $repo -c core.hooksPath=scripts/hooks push
    if ($LASTEXITCODE) { throw 'Push failed.' }
    # Nobody looked at these first. The app list is left out: it changes often and holds public names only.
    $published = git -C $repo -c core.quotepath=off diff --name-only $before HEAD -- $folders ':(exclude)adesktop/winget.txt'
    if ($published) { Send-Notification 'dotfiles published' (($published | Split-Path -Leaf) -join ', ') }
}
if (git -C $repo ls-files --unmerged) { throw 'Your uncommitted edits conflict with the pulled changes. Resolve them; a copy is in git stash.' }

$status = chezmoi --source $source status --include=files --path-style=absolute
if ($LASTEXITCODE) { throw 'chezmoi status failed' }
if ($status) {
    $status
    Write-Host "Synced, but the files above still differ. 'chezmoi apply <file>' takes the repo version."
    Write-Host "'chezmoi re-add <file>' keeps the home version; for a template, edit its .tmpl file in adesktop/ instead."
    Write-Host "'chezmoi forget <file>' drops a file that you deleted on purpose."
    Send-Notification 'dotfiles synced, but some files differ' 'See ~\.local\state\dotfiles-sync.log'
    exit 1
}
Write-Host "Synced $(Get-Date -Format 'yyyy-MM-dd HH:mm')."
