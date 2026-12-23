#!/bin/bash
set -euo pipefail

[[ "$(uname -s)" == "Darwin" ]] || exit 0

label="com.philosolog.capslock-no-delay"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

/usr/bin/plutil -lint "$plist" >/dev/null
/bin/launchctl enable "$domain/$label"
/bin/launchctl bootout "$domain" "$plist" >/dev/null 2>&1 || true
/bin/launchctl bootstrap "$domain" "$plist"

# Apply immediately as well as on future logins.
/usr/bin/hidutil property --set '{"CapsLockDelayOverride":0}'
