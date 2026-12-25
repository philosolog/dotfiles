# Rewrite adesktop/winget.txt from the installed apps, without runtimes that other installers bring along.
$ErrorActionPreference = 'Stop'
$list = Join-Path (Split-Path $PSScriptRoot) 'adesktop\winget.txt'
$skip = '^(Microsoft\.(AppInstaller|DirectX|DotNet\.|Edge$|GameInput|UI\.Xaml|VCLibs|VCRedist|WindowsAppRuntime)|Nvidia\.PhysX)'
# Installed outside winget here, so winget does not list them.
$extra = 'astral-sh.uv', 'CoreyButler.NVMforWindows', 'Mozilla.Firefox.DeveloperEdition'

$tmp = [IO.Path]::GetTempFileName()
try {
    winget export -o $tmp --source winget --disable-interactivity --accept-source-agreements | Out-Null
    if ($LASTEXITCODE) { throw "winget export failed ($LASTEXITCODE)" }
    $ids = (Get-Content $tmp -Raw | ConvertFrom-Json).Sources.Packages.PackageIdentifier
} finally { Remove-Item $tmp }
if (-not $ids) { throw 'winget export listed no apps' }

$ids = @($ids) + $extra | Where-Object { $_ -notmatch $skip } | Sort-Object -Unique
[IO.File]::WriteAllText($list, ($ids -join "`n") + "`n")
Write-Host "Wrote $list"
