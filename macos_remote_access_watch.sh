#!/bin/bash

set -eu

LOOKBACK_MINUTES="6"
STATE_DIR="${HOME}/.macos-remote-access-watch"
NOTIFY="1"
MAX_SEEN_LINES="5000"

usage() {
  cat <<'EOF'
Usage: macos_remote_access_watch.sh [--minutes N] [--state-dir PATH] [--no-notify]

Runs a lightweight poll for recent remote-access-related activity on macOS.
It is intended for scheduled execution via launchd.

Checks for:
- SSH activity
- Screen Sharing / Apple Remote Desktop / Remote Management activity
- Jamf Remote Assist activity

The script keeps a local seen-events file and only alerts on newly observed log lines.

Examples:
  ./macos_remote_access_watch.sh
  ./macos_remote_access_watch.sh --minutes 10
  ./macos_remote_access_watch.sh --state-dir "$HOME/.remote-watch"
  ./macos_remote_access_watch.sh --no-notify
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --minutes)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --minutes" >&2
        exit 1
      fi
      LOOKBACK_MINUTES="$2"
      shift 2
      ;;
    --state-dir)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --state-dir" >&2
        exit 1
      fi
      STATE_DIR="$2"
      shift 2
      ;;
    --no-notify)
      NOTIFY="0"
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

case "$LOOKBACK_MINUTES" in
  ''|*[!0-9]*)
    echo "--minutes must be a positive integer" >&2
    exit 1
    ;;
esac

if [ "$LOOKBACK_MINUTES" -le 0 ]; then
  echo "--minutes must be greater than 0" >&2
  exit 1
fi

mkdir -p "$STATE_DIR"

SEEN_FILE="$STATE_DIR/seen_events.txt"
ALERT_LOG="$STATE_DIR/alerts.log"
TMP_ALL="$(mktemp "$STATE_DIR/current_events.XXXXXX")"
TMP_NEW="$(mktemp "$STATE_DIR/new_events.XXXXXX")"

cleanup() {
  rm -f "$TMP_ALL" "$TMP_NEW"
}

trap cleanup EXIT

touch "$SEEN_FILE" "$ALERT_LOG"

LOG_BIN="/usr/bin/log"

collect_matches() {
  local label="$1"
  local predicate="$2"

  "$LOG_BIN" show --last "${LOOKBACK_MINUTES}m" --style compact --predicate "$predicate" 2>/dev/null |
    /usr/bin/awk -v category="$label" '
      /^Timestamp/ { next }
      /^Filtering the log data/ { next }
      /log run noninteractively/ { next }
      NF == 0 { next }
      $0 !~ /^[0-9]{4}-[0-9]{2}-[0-9]{2} / { next }
      { print category "\t" $0 }
    '
}

append_matches() {
  local label="$1"
  local predicate="$2"

  collect_matches "$label" "$predicate" >> "$TMP_ALL"
}

append_matches "SSH" 'process == "sshd" OR eventMessage CONTAINS[c] "sshd" OR process == "sshd-keygen-wrapper"'
append_matches "Screen Sharing / ARD" 'process == "screensharingd" OR process == "ARDAgent" OR process == "remotemanagementd" OR eventMessage CONTAINS[c] "ScreenSharing" OR eventMessage CONTAINS[c] "screensharing" OR eventMessage CONTAINS[c] "ARDAgent" OR eventMessage CONTAINS[c] "RemoteManagement" OR eventMessage CONTAINS[c] "remotemanagement"'
append_matches "Jamf Remote Assist" 'eventMessage CONTAINS[c] "jamfRemoteAssist" OR process CONTAINS[c] "jamfRemoteAssist" OR senderImagePath CONTAINS[c] "Remote Assist" OR senderImagePath CONTAINS[c] "jamfRemoteAssist" OR eventMessage CONTAINS[c] "Remote Assist"'

if [ ! -s "$TMP_ALL" ]; then
  echo "No remote-access-related activity found in the last ${LOOKBACK_MINUTES} minute(s)."
  exit 0
fi

/usr/bin/sort -u "$TMP_ALL" -o "$TMP_ALL"

/usr/bin/grep -Fvx -f "$SEEN_FILE" "$TMP_ALL" > "$TMP_NEW" || true

if [ ! -s "$TMP_NEW" ]; then
  echo "No new remote-access-related activity found in the last ${LOOKBACK_MINUTES} minute(s)."
  exit 0
fi

NEW_COUNT="$(/usr/bin/wc -l < "$TMP_NEW" | /usr/bin/tr -d ' ')"
SSH_COUNT="$(/usr/bin/grep -c '^SSH\t' "$TMP_NEW" || true)"
SCREEN_COUNT="$(/usr/bin/grep -c '^Screen Sharing / ARD\t' "$TMP_NEW" || true)"
JAMF_COUNT="$(/usr/bin/grep -c '^Jamf Remote Assist\t' "$TMP_NEW" || true)"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S %Z')"

{
  echo "[$TIMESTAMP] Detected $NEW_COUNT new remote-access-related event(s)"
  /usr/bin/awk -F '\t' '{ print "[" $1 "] " $2 }' "$TMP_NEW"
  echo
} >> "$ALERT_LOG"

cat "$TMP_NEW" >> "$SEEN_FILE"

SEEN_LINES="$(/usr/bin/wc -l < "$SEEN_FILE" | /usr/bin/tr -d ' ')"
if [ "$SEEN_LINES" -gt "$MAX_SEEN_LINES" ]; then
  TMP_SEEN="$(mktemp "$STATE_DIR/seen_events_trimmed.XXXXXX")"
  /usr/bin/tail -n "$MAX_SEEN_LINES" "$SEEN_FILE" > "$TMP_SEEN"
  mv "$TMP_SEEN" "$SEEN_FILE"
fi

notify() {
  local title="$1"
  local subtitle="$2"
  local message="$3"
  local escaped_title
  local escaped_subtitle
  local escaped_message

  escaped_title="${title//\\/\\\\}"
  escaped_title="${escaped_title//\"/\\\"}"
  escaped_subtitle="${subtitle//\\/\\\\}"
  escaped_subtitle="${escaped_subtitle//\"/\\\"}"
  escaped_message="${message//\\/\\\\}"
  escaped_message="${escaped_message//\"/\\\"}"

  /usr/bin/osascript -e "display notification \"${escaped_message}\" with title \"${escaped_title}\" subtitle \"${escaped_subtitle}\"" >/dev/null 2>&1 || true
}

SUMMARY="SSH: $SSH_COUNT, Screen Sharing/ARD: $SCREEN_COUNT, Jamf: $JAMF_COUNT"

if [ "$NOTIFY" = "1" ]; then
  notify "Remote Access Watch" "${NEW_COUNT} new event(s) in last ${LOOKBACK_MINUTES} minute(s)" "$SUMMARY"
fi

echo "Detected $NEW_COUNT new remote-access-related event(s)."
echo "$SUMMARY"
/usr/bin/awk -F '\t' '{ print "[" $1 "] " $2 }' "$TMP_NEW"
echo "Alert log: $ALERT_LOG"
