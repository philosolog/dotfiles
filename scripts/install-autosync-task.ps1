# Install a scheduled task that syncs the dotfiles daily at 1 AM, or as soon as possible after a missed run.
# Safe to rerun. Remove it with: Unregister-ScheduledTask dotfiles-sync
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
if ($repo -ne "$HOME\dotfiles") { throw "Clone the repo to $HOME\dotfiles and run this script from there." }
$logDir = "$HOME\.local\state"
New-Item -ItemType Directory -Force $logDir | Out-Null

# conhost --headless runs without a window flashing up. The log holds the last run only.
$sync = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\sync-adesktop-dotfiles.ps1`" -unattended"
$action = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument "--headless cmd.exe /c `"$sync < NUL > `"$logDir\dotfiles-sync.log`" 2>&1`""
$trigger = New-ScheduledTaskTrigger -Daily -At '01:00' # the Mac syncs at midnight
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask dotfiles-sync -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Start-ScheduledTask dotfiles-sync
Write-Host "Installed the dotfiles-sync task and started a run. Log: $logDir\dotfiles-sync.log"
