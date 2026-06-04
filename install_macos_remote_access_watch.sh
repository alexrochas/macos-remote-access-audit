#!/bin/bash

set -eu

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WATCH_SCRIPT="$SCRIPT_DIR/macos_remote_access_watch.sh"
LABEL="com.alexrocha.macos-remote-access-watch"
PLIST_DIR="${HOME}/Library/LaunchAgents"
PLIST_PATH="$PLIST_DIR/${LABEL}.plist"
INTERVAL_SECONDS="300"
LOOKBACK_MINUTES="6"

usage() {
  cat <<'EOF'
Usage: install_macos_remote_access_watch.sh [--interval-seconds N] [--minutes N]

Installs or updates a per-user LaunchAgent for macos_remote_access_watch.sh.

Examples:
  ./install_macos_remote_access_watch.sh
  ./install_macos_remote_access_watch.sh --interval-seconds 300 --minutes 6
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --interval-seconds)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --interval-seconds" >&2
        exit 1
      fi
      INTERVAL_SECONDS="$2"
      shift 2
      ;;
    --minutes)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --minutes" >&2
        exit 1
      fi
      LOOKBACK_MINUTES="$2"
      shift 2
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

case "$INTERVAL_SECONDS" in
  ''|*[!0-9]*)
    echo "--interval-seconds must be a positive integer" >&2
    exit 1
    ;;
esac

case "$LOOKBACK_MINUTES" in
  ''|*[!0-9]*)
    echo "--minutes must be a positive integer" >&2
    exit 1
    ;;
esac

if [ "$INTERVAL_SECONDS" -le 0 ]; then
  echo "--interval-seconds must be greater than 0" >&2
  exit 1
fi

if [ "$LOOKBACK_MINUTES" -le 0 ]; then
  echo "--minutes must be greater than 0" >&2
  exit 1
fi

if [ ! -x "$WATCH_SCRIPT" ]; then
  echo "Watcher script is missing or not executable: $WATCH_SCRIPT" >&2
  exit 1
fi

mkdir -p "$PLIST_DIR"

if [ -f "$PLIST_PATH" ]; then
  launchctl unload "$PLIST_PATH" >/dev/null 2>&1 || true
fi

cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${LABEL}</string>

  <key>ProgramArguments</key>
  <array>
    <string>${WATCH_SCRIPT}</string>
    <string>--minutes</string>
    <string>${LOOKBACK_MINUTES}</string>
  </array>

  <key>StartInterval</key>
  <integer>${INTERVAL_SECONDS}</integer>

  <key>RunAtLoad</key>
  <true/>

  <key>StandardOutPath</key>
  <string>/tmp/macos-remote-access-watch.stdout.log</string>

  <key>StandardErrorPath</key>
  <string>/tmp/macos-remote-access-watch.stderr.log</string>
</dict>
</plist>
EOF

launchctl load "$PLIST_PATH"

echo "Installed LaunchAgent: $PLIST_PATH"
echo "Schedule: every ${INTERVAL_SECONDS} second(s)"
echo "Watcher lookback: ${LOOKBACK_MINUTES} minute(s)"
