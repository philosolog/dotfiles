#!/usr/bin/env bash
# Update developer tools. Run nightly by the LaunchAgent that install-update-tools-launchagent.sh installs.
# One failed step is logged and the rest still run; the exit code is 1 if any step failed.

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
export NVM_DIR="$HOME/.nvm"
# nvm.sh breaks under `set -u`, so load it before strict mode.
source "$NVM_DIR/nvm.sh"
nvm use default >/dev/null

set -uo pipefail

failed=()
step() {
  echo "==> $(date '+%F %T') $*"
  "$@" || failed+=("$*")
}

# Codex runs a cached copy, so a pull alone would not update it.
update_workflows() {
  local repo="$HOME/agentic-workflows"
  # launchd has no terminal, so fail instead of waiting for a GitHub sign-in.
  GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never git -C "$repo" pull --ff-only &&
    claude plugin marketplace update philosolog-workflows &&
    claude plugin update agentic-workflows@philosolog-workflows &&
    python3 "$repo/scripts/package_openai.py" &&
    codex plugin add agentic-workflows@philosolog-workflows
}

step claude update
step codex update
step uv self update
step rustup update
step npm install -g npm@latest
step npm update -g
step brew update
step brew upgrade
step brew cleanup
step update_workflows

if ((${#failed[@]})); then
  printf '==> Failed: %s\n' "${failed[@]}" >&2
  osascript -e "display notification \"Failed: ${failed[*]}\" with title \"Tool updates failed\""
  exit 1
fi
echo "==> $(date '+%F %T') All updates finished."
