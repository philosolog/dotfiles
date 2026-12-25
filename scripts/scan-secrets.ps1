# Fail if this clone holds anything secret-like in adesktop/ or in a commit that is not pushed yet.
# Prints file and rule names only, so a suspected secret never enters logs.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot

# Checked in every file.
$tokenRules = [ordered]@{
    'aws key'        = '\b(AKIA|ASIA)[0-9A-Z]{16}\b'
    'github token'   = 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}'
    'gitlab token'   = 'glpat-[\w-]{20,}'
    'sk- key'        = '\bsk-[\w-]{20,}'
    'stripe key'     = '[rs]k_(live|test)_\w{10,}'
    'slack token'    = 'xox[abeprs]-[\w-]{10,}'
    'google key'     = 'AIza[\w-]{35}'
    'npm token'      = 'npm_[A-Za-z0-9]{36}'
    'hf token'       = 'hf_[A-Za-z0-9]{30,}'
    'wakatime key'   = 'waka_[0-9a-f-]{30,}'
    'linear key'     = 'lin_(api|oauth)_\w{20,}'
    'jwt'            = 'eyJ[\w-]{10,}\.eyJ'
    'private key'    = '-----BEGIN [A-Z ]*PRIVATE KEY'
    'url password'   = '://[^/\s:@]+:[^/\s@]+@'
}
# Checked in adesktop/ only: these would flag ordinary code.
$strictRules = [ordered]@{
    'secret-like setting' = '(?i)(token|secret|passw(or)?d|passphrase|pwd|(api|access|auth)[_-]?key|credential|bearer|_auth)[\w.-]*["'']?\s*[:=]\s*["'']?[^\s"'',;{}\[\]]{8,}'
    'long random string'  = '(?<!\w)(?=[A-Za-z+]*\d)(?=[\d+]*[A-Za-z])[A-Za-z0-9+]{32,}'
}
$badName = '(?i)(credential|cookie|history|(^|/)(dot_|private_)*(auth|hosts)\.(json|toml|yml)$|(^|/)(dot_|private_)*env(\.|$)|id_(rsa|dsa|ecdsa|ed25519)|\.(pem|key|pfx|p12|kdbx|sqlite\d?|db)$|UploadersConfig)'

$hits = New-Object 'System.Collections.Generic.HashSet[string]'
function Test-Text([string]$path, [string]$text, [string]$where) {
    foreach ($rule in $tokenRules.GetEnumerator()) {
        if ($text -cmatch $rule.Value) { [void]$hits.Add("$path ($($rule.Key), $where)") }
    }
    if (-not $path.StartsWith('adesktop/')) { return }
    foreach ($rule in $strictRules.GetEnumerator()) {
        if ($text -match $rule.Value) { [void]$hits.Add("$path ($($rule.Key), $where)") }
    }
    if ($path -match $badName) { [void]$hits.Add("$path (file name, $where)") }
    if ($text.Contains([char]0)) { [void]$hits.Add("$path (binary, cannot be scanned, $where)") }
}

$files = git -C $repo -c core.quotepath=off ls-files -co --exclude-standard
if ($LASTEXITCODE) { throw 'git ls-files failed' }
foreach ($file in $files) {
    $full = Join-Path $repo $file
    if (Test-Path -LiteralPath $full -PathType Leaf) { Test-Text $file ([IO.File]::ReadAllText($full)) 'working tree' }
}

# Every line that any local commit would make public, even if a later commit removes it.
$log = git -C $repo -c core.quotepath=off log -p --diff-merges=separate --text --no-color --no-ext-diff --no-textconv --format= HEAD --branches --tags --not --remotes
if ($LASTEXITCODE) { throw 'git log failed' }
$path = ''
foreach ($line in $log) {
    if ($line.StartsWith('+++ ')) { $path = $line.Substring(4) -replace '^b/', '' }
    elseif ($line.StartsWith('+')) { Test-Text $path $line.Substring(1) 'unpushed commit' }
}

if ($hits.Count) {
    Write-Host 'Secret-like content found:'
    $hits | Sort-Object | ForEach-Object { Write-Host "  $_" }
    Write-Host 'Remove it from the file, and from any commit that has it, before pushing.'
    exit 1
}
Write-Host 'No secrets found.'
exit 0
