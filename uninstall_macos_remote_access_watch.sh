#!/bin/bash

set -eu

LABEL="com.alexrocha.macos-remote-access-watch"
PLIST_PATH="${HOME}/Library/LaunchAgents/${LABEL}.plist"
STATE_DIR="${HOME}/.macos-remote-access-watch"
REMOVE_STATE="0"

usage() {
  cat <<'EOF'
Usage: uninstall_macos_remote_access_watch.sh [--remove-state]

Unloads and removes the per-user LaunchAgent for macos_remote_access_watch.sh.

Options:
  --remove-state   Also remove the watcher alert history and deduplication state

Examples:
  ./uninstall_macos_remote_access_watch.sh
  ./uninstall_macos_remote_access_watch.sh --remove-state
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --remove-state)
      REMOVE_STATE="1"
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -f "$PLIST_PATH" ]; then
  launchctl unload "$PLIST_PATH" >/dev/null 2>&1 || true
  rm -f "$PLIST_PATH"
  echo "Removed LaunchAgent: $PLIST_PATH"
else
  echo "LaunchAgent not found: $PLIST_PATH"
fi

if [ "$REMOVE_STATE" = "1" ]; then
  rm -rf "$STATE_DIR"
  echo "Removed watcher state: $STATE_DIR"
fi
