# Set up a Windows machine: install the apps, then apply the dotfiles. Safe to rerun.
$repo = Split-Path $PSScriptRoot
$source = Join-Path $repo 'adesktop'
$failed = @()

# Exit codes for "already installed" and "no newer version".
$ok = 0, -1978335135, -1978335189
foreach ($id in Get-Content "$source\winget.txt") {
    # Without this, Visual Studio comes without the linker that cargo and Swift need.
    $extra = @()
    if ($id -eq 'Microsoft.VisualStudio.2022.Community') { $extra = '--custom', '--add Microsoft.VisualStudio.Component.VC.Tools.x86.x64' }
    winget install --id $id -e --source winget --no-upgrade --accept-source-agreements --accept-package-agreements --disable-interactivity @extra
    if ($LASTEXITCODE -notin $ok) { $failed += $id }
}

# Tools that winget does not cover.
$ucrt = 'C:\msys64\ucrt64\bin'
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $ucrt) { [Environment]::SetEnvironmentVariable('Path', "$ucrt;$userPath", 'User') }
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
# The first run may update only the MSYS2 core and stop.
C:\msys64\usr\bin\bash.exe -lc 'pacman -Syu --noconfirm'
C:\msys64\usr\bin\bash.exe -lc 'pacman -Syu --needed --noconfirm mingw-w64-ucrt-x86_64-{gcc,cmake,gdb,ninja}'
if ($LASTEXITCODE) { $failed += 'MSYS2 toolchain' }
foreach ($tool in 'mypy', 'zotero-mcp-server') { uv tool install $tool; if ($LASTEXITCODE) { $failed += $tool } }
uv tool update-shell
foreach ($crate in 'selene', 'typst-cli') { cargo install --locked $crate; if ($LASTEXITCODE) { $failed += $crate } }

Copy-Item "$repo\scripts\hooks\pre-push" "$repo\.git\hooks\pre-push"
chezmoi --source $source apply
if ($LASTEXITCODE) { $failed += 'chezmoi apply' }

if ($failed) { Write-Host "Finished, but these failed: $($failed -join ', ')"; exit 1 }
Write-Host 'Bootstrap complete. Next: sign in to 1Password, gh, browsers, Tailscale and VS Code Sync Settings.'
Write-Host 'After a first git push has signed you in to GitHub, run scripts\install-autosync-task.ps1 for a daily sync.'
