#!/usr/bin/env bash
set -euo pipefail
# launchd failures are otherwise silent; show one as a notification.
trap 'rc=$?; ((rc)) && osascript -e "display notification \"See ~/Library/Logs/dotfiles-sync.err.log\" with title \"dotfiles sync failed\""' EXIT

# macOS forgets this at restart, and this script already runs at login.
hidutil property --set '{"CapsLockDelayOverride":0}' >/dev/null || true
# Karabiner releases the built-in keyboard during sleep and takes it back about 3 s after wake. A Caps Lock
# press in that gap turns on the light but not Caps Lock, so ignore the key there. Karabiner still sends it.
# shortcut: Caps Lock on the built-in keyboard needs Karabiner running; remove this if Karabiner goes.
hidutil property --matching '{"Product":"Apple Internal Keyboard / Trackpad","PrimaryUsagePage":1,"PrimaryUsage":6}' \
  --set '{"UserKeyMapping":[{"HIDKeyboardModifierMappingSrc":0x700000039,"HIDKeyboardModifierMappingDst":0x700000000}]}' >/dev/null || true

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_dir="$repo_dir/amac"

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

if ! command -v chezmoi >/dev/null 2>&1; then
  echo "chezmoi not found" >&2
  exit 1
fi

# HEAD is detached during a rebase too. Commits made there are on no branch and are easy to lose.
if [[ "$(git -C "$repo_dir" symbolic-ref -q --short HEAD)" != main ]]; then
  echo "$repo_dir is not on main; finish or abort the work there first. Nothing was synced." >&2
  exit 1
fi
if [[ -n "$(git -C "$repo_dir" ls-files --unmerged)" ]]; then
  echo "$repo_dir has unresolved merge conflicts. Nothing was synced." >&2
  exit 1
fi
for ref in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD; do
  if git -C "$repo_dir" rev-parse -q --verify "$ref" >/dev/null; then
    echo "$repo_dir has an unfinished merge, cherry-pick or revert. Nothing was synced." >&2
    exit 1
  fi
done
# The pull below always fails on these, but only after a commit that may hold half of a move.
if [[ -n "$(git -C "$repo_dir" diff --name-only --no-renames --diff-filter=A -- . ':(exclude)amac' ':(exclude)shared' ':(exclude)scripts' ':(exclude)README.md' ':(exclude).gitignore')" ]]; then
  echo "$repo_dir has files marked with 'git add -N' outside amac/, shared/ and scripts/; add or reset them first. Nothing was synced." >&2
  exit 1
fi

"$repo_dir/scripts/refresh-brewfile.sh"

# A bare re-add copies every differing home file over the repo, which reverts repo edits that
# were never applied. Column 1 of status is set only when the home file itself changed.
# shortcut: a file edited on both sides keeps the home version; the repo edit stays in git history or git stash.
chezmoi_status="$(chezmoi --source "$source_dir" status --include=files --path-style=absolute)"
if grep -q '^[AM]M ' <<<"$chezmoi_status"; then
  # An uncommitted repo edit is not in history yet, so stash a copy before re-add can replace it.
  # This works on a copy of the index, so a sync that is blocked later leaves nothing staged.
  (
    index="$(git -C "$repo_dir" rev-parse --absolute-git-dir)/index"
    GIT_INDEX_FILE="$(mktemp)"
    export GIT_INDEX_FILE
    trap 'rm -f "$GIT_INDEX_FILE"' EXIT
    cp "$index" "$GIT_INDEX_FILE"
    # Add only untracked and intent-to-add files: stash skips the first and fails on the second.
    # Adding the rest would drop staged versions.
    {
      git -C "$repo_dir" ls-files -z --others --exclude-standard -- amac
      git -C "$repo_dir" diff -z --name-only --no-renames --diff-filter=A
    } | xargs -0 git -C "$repo_dir" add --
    if ! git -C "$repo_dir" diff --quiet HEAD -- amac ':(exclude)amac/Brewfile' ||
      ! git -C "$repo_dir" diff --cached --quiet HEAD -- amac ':(exclude)amac/Brewfile'; then
      git -C "$repo_dir" stash store -m "Repo edits before dotfiles sync" "$(git -C "$repo_dir" stash create)"
      echo "Uncommitted amac/ edits were copied to git stash before home files were re-added." >&2
    fi
  )
fi
while IFS= read -r line; do
  case "$line" in
    [AM]M\ *) chezmoi --source "$source_dir" re-add "${line:3}" </dev/null ;;
  esac
done <<<"$chezmoi_status"

if ! command -v rg >/dev/null 2>&1; then
  echo "ripgrep is required for the secret scan; not committing." >&2
  exit 1
fi

secret_pattern='(token|secret|password|passwd|api[_-]?key|apikey|_key["'\'']?[[:space:]]*[=:]|credential|bearer|oauth|client_secret|BEGIN .*PRIVATE KEY|ghp_|github_pat_|sk-[A-Za-z0-9]|xox[baprs]-|_auth)'
# Report filenames only, so suspected secrets never enter launchd logs.
if rg -l --text --hidden --no-ignore --glob '!Brewfile' --glob '!dot_gitconfig' -i "$secret_pattern" "$source_dir"; then
  echo "Secret-like strings found. Review the listed files; not committing." >&2
  exit 1
else
  scan_status=$?
  if [[ "$scan_status" != 1 ]]; then
    echo "Secret scan failed; not committing." >&2
    exit "$scan_status"
  fi
fi

if [[ ! -r "$source_dir/dot_gitconfig" ]]; then
  echo "Cannot read dot_gitconfig for the secret scan; not committing." >&2
  exit 1
fi

# Exempt only the existing, reviewed Git credential sections and helper path.
# Other lines, including credential values, still pass through the scan.
if awk '
  $0 == "[credential]" { next }
  $0 == "[credential \"https://dev.azure.com\"]" { next }
  $0 ~ /^[[:space:]]*helper = \/usr\/local\/share\/gcm-core\/git-credential-manager$/ { next }
  { print }
' "$source_dir/dot_gitconfig" | rg -i "$secret_pattern" >/dev/null; then
  echo "Secret-like strings found in dot_gitconfig; not committing." >&2
  exit 1
else
  scan_status=$?
  if [[ "$scan_status" != 1 ]]; then
    echo "Git config secret scan failed; not committing." >&2
    exit "$scan_status"
  fi
fi

# Background jobs must fail instead of waiting for terminal credentials.
export GIT_TERMINAL_PROMPT=0
export GCM_INTERACTIVE=never

git -C "$repo_dir" add .gitignore README.md amac shared scripts

if ! git -C "$repo_dir" diff --cached --quiet; then
  git -C "$repo_dir" commit -m "Update amac recovery state"
fi

if ! git -C "$repo_dir" pull --rebase --autostash; then
  # After a conflict, go back to main with the local commits intact.
  git -C "$repo_dir" rebase --abort 2>/dev/null || true
  echo "Pull failed; local commits are kept on main and were not pushed." >&2
  exit 1
fi
ahead="$(git -C "$repo_dir" rev-list --count '@{upstream}..HEAD')"
if (( ahead > 0 )); then
  # The scan above covers amac/ only. This one covers every line about to become public,
  # including shared/, scripts, the Brewfile and commits made by hand.
  token_pattern='AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|glpat-[A-Za-z0-9_-]{20,}|sk-[A-Za-z0-9_-]{20,}|[rs]k_(live|test)_[A-Za-z0-9]{10,}|xox[abeprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|npm_[A-Za-z0-9]{36}|hf_[A-Za-z0-9]{30,}|eyJ[A-Za-z0-9_-]{10,}\.eyJ|-----BEGIN [A-Z ]*PRIVATE KEY|://[^/[:space:]:@]+:[^/[:space:]@]+@'
  outgoing="$(git -C "$repo_dir" log -p --diff-merges=separate --text --no-color --no-ext-diff --no-textconv --format= '@{upstream}..HEAD')"
  if rg --text "^\+.*($token_pattern)" <<<"$outgoing" >/dev/null; then
    echo "Token-like string in unpushed commits; not pushing. Remove it from those commits, not only from the file." >&2
    exit 1
  else
    scan_status=$?
    if [[ "$scan_status" != 1 ]]; then
      echo "Outgoing secret scan failed; not pushing." >&2
      exit "$scan_status"
    fi
  fi
  git -C "$repo_dir" push
fi

# Checked after the pull so that a change is reported by the run that fetches it.
chezmoi_status="$(chezmoi --source "$source_dir" status --include=files --path-style=absolute)"
if [[ -n "$chezmoi_status" ]]; then
  echo "Synced, but these files still differ between the repo and home:" >&2
  echo "$chezmoi_status" >&2
  echo "To take the repo version, or to restore a file that is missing at home ( A or DA), run 'chezmoi apply <file>'." >&2
  echo "To keep the home version, run 'chezmoi re-add <file>'. For a template, edit its .tmpl file in the repo instead." >&2
  echo "Only if you deleted a file on purpose and want it out of the repo too, run 'chezmoi forget <file>'." >&2
  exit 1
fi

mkdir -p "$HOME/.local/state"
touch "$HOME/.local/state/dotfiles-sync.last-success"
