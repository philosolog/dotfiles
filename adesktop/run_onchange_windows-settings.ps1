# Explorer, taskbar, theme and input settings. Sign out and in to see all of them.
$ErrorActionPreference = 'Stop'
$cv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'
$settings = @(
    # Explorer: show hidden files and extensions, open the tree at the current folder.
    , @("$cv\Explorer\Advanced", 'Hidden', 1)
    , @("$cv\Explorer\Advanced", 'HideFileExt', 0)
    , @("$cv\Explorer\Advanced", 'NavPaneExpandToCurrentFolder', 1)
    # Taskbar: left aligned, seconds in the clock, no search box or task view, labels until full.
    , @("$cv\Explorer\Advanced", 'TaskbarAl', 0)
    , @("$cv\Explorer\Advanced", 'ShowSecondsInSystemClock', 1)
    , @("$cv\Explorer\Advanced", 'ShowTaskViewButton', 0)
    , @("$cv\Explorer\Advanced", 'TaskbarGlomLevel', 1)
    , @("$cv\Search", 'SearchboxTaskbarMode', 0)
    # Start: more pins, no recommendations.
    , @("$cv\Explorer\Advanced", 'Start_Layout', 1)
    , @("$cv\Explorer\Advanced", 'Start_IrisRecommendations', 0)
    # Dark theme.
    , @("$cv\Themes\Personalize", 'AppsUseLightTheme', 0)
    , @("$cv\Themes\Personalize", 'SystemUsesLightTheme', 0)
    # Input: no mouse acceleration, shortest key repeat delay, no Sticky Keys shortcut.
    , @('HKCU:\Control Panel\Mouse', 'MouseSpeed', '0')
    , @('HKCU:\Control Panel\Mouse', 'MouseThreshold1', '0')
    , @('HKCU:\Control Panel\Mouse', 'MouseThreshold2', '0')
    , @('HKCU:\Control Panel\Keyboard', 'KeyboardDelay', '0')
    , @('HKCU:\Control Panel\Accessibility\StickyKeys', 'Flags', '506')
)
foreach ($s in $settings) {
    if (-not (Test-Path $s[0])) { New-Item -Path $s[0] -Force | Out-Null }
    Set-ItemProperty -Path $s[0] -Name $s[1] -Value $s[2]
}
# Windows 10 style right-click menu.
New-Item -Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' -Value '' -Force | Out-Null
