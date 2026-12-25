# Set up a Windows machine: install the apps, then apply the dotfiles. Safe to rerun.
$repo = Split-Path $PSScriptRoot
$source = Join-Path $repo 'adesktop'
$failed = @()

# Exit codes for "already installed" and "no newer version".
$ok = 0, -1978335135, -1978335189
foreach ($id in Get-Content "$source\winget.txt") {
    winget install --id $id -e --source winget --no-upgrade --accept-source-agreements --accept-package-agreements --disable-interactivity
    if ($LASTEXITCODE -notin $ok) { $failed += $id }
}

# Tools that winget does not cover.
$ucrt = 'C:\msys64\ucrt64\bin'
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $ucrt) { [Environment]::SetEnvironmentVariable('Path', "$ucrt;$userPath", 'User') }
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + [Environment]::GetEnvironmentVariable('Path', 'Machine')
C:\msys64\usr\bin\bash.exe -lc 'pacman -Syu --needed --noconfirm mingw-w64-ucrt-x86_64-{gcc,cmake,gdb,ninja}'
if ($LASTEXITCODE) { $failed += 'MSYS2 toolchain' }
foreach ($tool in 'mypy', 'zotero-mcp-server') { uv tool install $tool; if ($LASTEXITCODE) { $failed += $tool } }
foreach ($crate in 'selene', 'typst-cli') { cargo install --locked $crate; if ($LASTEXITCODE) { $failed += $crate } }

git -C $repo config core.hooksPath scripts/hooks
chezmoi --source $source apply
if ($LASTEXITCODE) { $failed += 'chezmoi apply' }

if ($failed) { Write-Host "Finished, but these failed: $($failed -join ', ')"; exit 1 }
Write-Host 'Bootstrap complete. Next: sign in to 1Password, gh, browsers, Tailscale and VS Code Sync Settings.'
