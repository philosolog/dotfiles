# dotφles

My workstation dotfiles, automatically managed with [chezmoi](https://github.com/twpayne/chezmoi).

## Agent rules

Claude Code and Codex on both computers read `shared/AGENTS.md`. Edit it there, not at
home, then run `chezmoi apply ~/.codex/AGENTS.md`. Both syncs publish it; the other
computer needs the same apply after its next sync.

## amac

Initialization:
```sh
git clone https://github.com/philosolog/dotfiles.git ~/dotfiles
~/dotfiles/scripts/bootstrap-amac.sh
```

Manual chezmoi apply:
```sh
git clone https://github.com/philosolog/dotfiles.git ~/dotfiles
chezmoi --source ~/dotfiles/amac apply
```

Update tracked files, app list, commit, and push:
```sh
~/dotfiles/scripts/sync-amac-dotfiles.sh
```
Optional: install a LaunchAgent that runs sync at login and daily at 12:00 AM local time
(also turns off the Caps Lock delay):
```sh
~/dotfiles/scripts/install-autosync-launchagent.sh
```

If the Mac is asleep at 12:00 AM, the daily run catches up on wake. The installer
also starts a run immediately. Only dotfiles already managed by chezmoi are
refreshed; add new files with `chezmoi add` first.

Check the service with `launchctl print gui/$(id -u)/com.philosolog.dotfiles-sync`.
Logs are in `~/Library/Logs/dotfiles-sync.log` and `dotfiles-sync.err.log`.
Network or Git authentication failures are logged; another attempt occurs at the
next scheduled run or login. Git credentials must work without an interactive prompt.
Each run pulls even when local files are unchanged. Remote changes stay in the
repo until applied with chezmoi. Until then each run still syncs the other files
but reports failure and lists the unapplied ones: use `chezmoi apply <file>` to
take the repo version or `chezmoi re-add <file>` to keep the home version. For a
template, edit its `.tmpl` file instead of using `re-add`. A file deleted at home
is listed too: `chezmoi apply <file>` restores it, and `chezmoi forget <file>`
removes it from the repo.

If a dotfile was edited both at home and in the repo, the home version wins.
Uncommitted repo edits are copied to `git stash` first.

A run stops without pushing if the clone is not on `main`, has an unfinished
merge, cannot be rebased, or has a secret-like string in `amac/` or in any
unpushed commit. Everything under `amac/`, `shared/`, `scripts/` and this README is
committed and becomes public. The scan knows common token formats only, so keep
secrets out of these files. Successful runs touch
`~/.local/state/dotfiles-sync.last-success`. New zsh sessions warn if this file
is missing or at least 48 hours old. Failed runs send a macOS notification.

Both LaunchAgents run `/bin/bash`, so System Settings > General > Login Items &
Extensions lists them as "bash" from an unknown developer. Keep "Allow in the
Background" on for them, or launchd never loads the jobs.

## adesktop

Initialization, in PowerShell:
```powershell
winget install Git.Git
# Open a new PowerShell window, then:
git clone https://github.com/philosolog/dotfiles.git $HOME\dotfiles
powershell -ExecutionPolicy Bypass -File $HOME\dotfiles\scripts\bootstrap-adesktop.ps1
```
This installs the apps in `adesktop/winget.txt`, the MSYS2 compilers and a few uv
and cargo tools, then applies the dotfiles and the Explorer, taskbar, theme and input
settings in `adesktop/run_onchange_windows-settings.ps1`. If OneDrive backs up
Documents, turn that off first: chezmoi writes to `~\Documents`.

Update tracked files and app list, review the changes, then commit and push:
```powershell
powershell -ExecutionPolicy Bypass -File $HOME\dotfiles\scripts\sync-adesktop-dotfiles.ps1
```

`scripts/scan-secrets.ps1` runs before each sync commit and, through a pre-push hook,
before every `git push` from this clone. It checks the files and all unpushed commits,
and prints file names only. It knows common secret formats, not private names, so read
the diff that the sync shows. If you answer `n`, the daily task below stops too, until
you publish or undo the change in a sync by hand. The bootstrap installs the hook; in another Windows clone
run `cp scripts/hooks/pre-push .git/hooks/`. `adesktop/.chezmoiignore` lists files with
credentials or private data, which `chezmoi add` then refuses.

Optional: install a scheduled task that runs the sync daily at 1:00 AM, or soon after the
PC is next on:
```powershell
powershell -ExecutionPolicy Bypass -File $HOME\dotfiles\scripts\install-autosync-task.ps1
```
It publishes `adesktop/` and `shared/` without asking if the scan passes, so keep
private text out of the tracked files. A notification names the files it published, except the app list, and reports any
failure. The last run is in `~\.local\state\dotfiles-sync.log`; Task Scheduler itself
always shows success. As on the Mac, remote changes stay in the repo until you apply them.

VS Code settings are not here: Sync Settings keeps them in a private repo.

## Tool updates

Install a LaunchAgent that updates Claude Code, Codex, uv, rustup, npm and
Homebrew daily at 12:30 AM:
```sh
~/dotfiles/scripts/install-update-tools-launchagent.sh
```

Run updates by hand with `~/dotfiles/scripts/update-tools.sh`. Logs are in
`~/Library/Logs/update-tools.log` and `update-tools.err.log`.

Never tracked: shell histories, SSH keys, Docker auth config, WakaTime config, app preference plists by default, and cached/binary editor data.
