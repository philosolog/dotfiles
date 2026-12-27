# Fail if this clone holds anything secret-like in its files or in a commit that is not pushed yet.
# Prints file and rule names only, so a suspected secret never enters logs.
# The pre-push hook passes all three arguments; by hand none is needed.
param([string]$repo, [string]$remote = 'origin', [Parameter(ValueFromRemainingArguments)][string[]]$commits)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8 # as git writes it
if (-not $repo) { $repo = Split-Path $PSScriptRoot }

# Checked in every file and commit message.
$tokenRules = [ordered]@{
    'aws key'       = '\b(AKIA|ASIA)[0-9A-Z]{16}\b'
    'github token'  = 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_\w{20,}'
    'gitlab token'  = 'glpat-[\w-]{20,}'
    'sk- key'       = '\bsk-[\w-]{20,}'
    'stripe key'    = '[rs]k_(live|test)_\w{10,}'
    'slack token'   = 'xox[abeprs]-[\w-]{10,}'
    'google key'    = 'AIza[\w-]{35}|\b(AQ|ya29)\.[\w-]{30,}'
    'npm token'     = 'npm_[A-Za-z0-9]{36}'
    'hf token'      = 'hf_[A-Za-z0-9]{30,}'
    'wakatime key'  = 'waka_[0-9a-f-]{30,}'
    'linear key'    = 'lin_(api|oauth)_\w{20,}'
    # Supabase, Groq, Notion, Vercel, Cloudflare, DigitalOcean, Docker, 1Password, Tailscale, Google, PyPI, xAI
    'service token' = '\b(sbp|sb_secret|gsk|ntn|secret|vc[a-z]|cf(ut|at|k)|dop_v1|dckr_pat|ops)_(?=[\w-]*\d)[\w-]{20,}|(tskey|GOCSPX|pypi|xai)-(?=[\w-]*\d)[\w-]{20,}'
    'discord token' = '\b[MNO][\w-]{23,27}\.[\w-]{6}\.[\w-]{27,}'
    'webhook url'   = 'hooks\.slack\.com/services/\w|discord(app)?\.com/api/webhooks/\d'
    'bearer value'  = '[Bb]earer\s+(?=\S*\d)[\w.~+/=-]{16,}'
    'jwt'           = 'eyJ[\w-]{10,}\.eyJ'
    'private key'   = '-----BEGIN [A-Z ]*PRIVATE KEY'
    'url password'  = '://[^/\s:@]*:[^/\s@]+@'
    'quoted secret' = '(?i)(token|secret|passw(or)?d|passphrase|_key|apikey)["'']?\s*[:=]\s*(["''])(?=[^"'']*\d)[^\s"''$(){}<>%]{16,}\3'
}
# Checked in adesktop/ and shared/ only: these would flag ordinary code.
$strictRules = [ordered]@{
    'secret-like setting' = '(?i)(token|secret|passw(or)?d|passphrase|pwd|(api|access|auth)[_-]?key|credential|bearer|_auth|_key)(?!Helper|Store)[\w.-]*(["'']?\s*[:=]|["'']\s*,(?=\s*["'']))\s*["'']?[^\s"'',;{}\[\]]{8,}'
    'auth header or flag' = '(?i)(\bbearer|authorization["'']?\s*[:=]\s*["'']?\w+)\s+[\w.~+/=-]{8,}|--[\w-]*(token|secret|password|passphrase|(api|access|auth)-?key)["'',\s]+(?!-)[^\s"'',;{}\[\]$%<]{8,}'
    'long random string'  = '(?<![A-Za-z0-9+])(?=[A-Za-z+]*\d)(?=[\d+]*[A-Za-z])[A-Za-z0-9+]{32,}'
}
$badName = '(?i)(credential|cookie|history|(^|/)(dot_|private_)*(auth|hosts)\.(json|toml|yml)$|(^|/)(dot_|private_)*env(\.|$)|id_(rsa|dsa|ecdsa|ed25519)|\.(pem|key|pfx|p12|kdbx|sqlite\d?|db)$|UploadersConfig)'

$hits = New-Object 'System.Collections.Generic.HashSet[string]'
function Test-Text([string]$path, [string]$text, [string]$where) {
    # Windows PowerShell writes UTF-16, which git shows with a NUL after each letter.
    $binary = $text.Contains([char]0)
    $text = $text.Replace("`0", '') -creplace '\bssh-(ed25519|rsa) AAAA[\w+/=]+', '' # public keys
    foreach ($rule in $tokenRules.GetEnumerator()) {
        if ($text -cmatch $rule.Value) { [void]$hits.Add("$path ($($rule.Key), $where)") }
    }
    if ($path -notmatch '^(adesktop|shared)/') { return }
    foreach ($rule in $strictRules.GetEnumerator()) {
        if ($text -match $rule.Value) { [void]$hits.Add("$path ($($rule.Key), $where)") }
    }
    if ($path -match $badName) { [void]$hits.Add("$path (file name, $where)") }
    if ($binary) { [void]$hits.Add("$path (binary, cannot be scanned, $where)") }
}

$files = git -C $repo -c core.quotepath=off ls-files -co --exclude-standard
if ($LASTEXITCODE) { throw 'git ls-files failed' }
foreach ($file in $files) {
    $full = Join-Path $repo $file
    if (Test-Path -LiteralPath $full -PathType Leaf) { Test-Text $file ([IO.File]::ReadAllText($full)) 'working tree' }
}

# Every line and message that a local commit would make public, even if a later commit removes it.
# Added lines start with '>' here, so '+++ ' is always a file header. Messages are indented by one
# space, so that '- item' is not taken for a removed line.
$log = git -C $repo -c core.quotepath=off log -p -U0 '--output-indicator-new=>' --diff-merges=separate --text --no-color --no-ext-diff --no-textconv '--format=+++ commit message%n%w(0,1,1)%B' HEAD --branches --tags $commits --not "--remotes=$remote"
if ($LASTEXITCODE) { throw 'git log failed' }
$path = ''
foreach ($line in $log) {
    if ($line.StartsWith('+++ ')) { $path = $line.Substring(4) -replace '^b/', '' }
    elseif (-not $line.StartsWith('-')) { Test-Text $path ($line -replace '^>', '') 'unpushed commit' }
}

if ($hits.Count) {
    Write-Host 'Secret-like content found:'
    $hits | Sort-Object | ForEach-Object { Write-Host "  $_" }
    Write-Host 'Remove it from the file, and from any commit that has it, before pushing.'
    exit 1
}
Write-Host 'No secrets found.'
exit 0
