#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
expected_repo_dir="$HOME/dotfiles"
plist="$HOME/Library/LaunchAgents/com.philosolog.update-tools.plist"
log_dir="$HOME/Library/Logs"

if [[ "$repo_dir" != "$expected_repo_dir" ]]; then
  echo "Refusing to install from $repo_dir" >&2
  echo "Clone repo to $expected_repo_dir and run this script from there." >&2
  exit 1
fi

mkdir -p "$(dirname "$plist")" "$log_dir"

# 12:30 AM keeps brew upgrade clear of the 12:00 AM dotfiles sync, which also runs brew.
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.philosolog.update-tools</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$repo_dir/scripts/update-tools.sh</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key>
    <integer>0</integer>
    <key>Minute</key>
    <integer>30</integer>
  </dict>
  <key>StandardOutPath</key>
  <string>$log_dir/update-tools.log</string>
  <key>StandardErrorPath</key>
  <string>$log_dir/update-tools.err.log</string>
</dict>
</plist>
PLIST

plutil -lint "$plist" >/dev/null
launchctl enable "gui/$(id -u)/com.philosolog.update-tools"
launchctl bootout "gui/$(id -u)" "$plist" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "Installed update-tools LaunchAgent: $plist"
