#!/bin/bash

set -u

HOURS="24"
OUTPUT_DIR=""

usage() {
  cat <<'EOF'
Usage: macos_remote_access_check.sh [--hours N] [--output-dir PATH]

Runs a local macOS remote-access triage for:
- SSH activity
- Screen Sharing / Remote Management activity
- Jamf Remote Assist activity
- Recent login sessions

Outputs:
- summary.txt: human-readable summary
- full log files for each check

Examples:
  ./macos_remote_access_check.sh
  ./macos_remote_access_check.sh --hours 48
  ./macos_remote_access_check.sh --output-dir ./audit-output
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --hours)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --hours" >&2
        exit 1
      fi
      HOURS="$2"
      shift 2
      ;;
    --output-dir)
      if [ "$#" -lt 2 ]; then
        echo "Missing value for --output-dir" >&2
        exit 1
      fi
      OUTPUT_DIR="$2"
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

case "$HOURS" in
  ''|*[!0-9]*)
    echo "--hours must be a positive integer" >&2
    exit 1
    ;;
esac

if [ "$HOURS" -le 0 ]; then
  echo "--hours must be greater than 0" >&2
  exit 1
fi

if [ -z "$OUTPUT_DIR" ]; then
  OUTPUT_DIR="./macos-access-check-$(date +%Y%m%d-%H%M%S)"
fi

mkdir -p "$OUTPUT_DIR" || exit 1

SUMMARY_FILE="$OUTPUT_DIR/summary.txt"
LAST_FILE="$OUTPUT_DIR/last.txt"
SSH_FILE="$OUTPUT_DIR/ssh.log"
SCREEN_FILE="$OUTPUT_DIR/screen_sharing_and_ard.log"
JAMF_FILE="$OUTPUT_DIR/jamf_remote_assist.log"
AUTH_FILE="$OUTPUT_DIR/auth_and_login.log"
SERVICES_FILE="$OUTPUT_DIR/service_status.txt"

LOG_BIN="/usr/bin/log"

run_log_query() {
  local outfile="$1"
  local predicate="$2"

  "$LOG_BIN" show --last "${HOURS}h" --style compact --predicate "$predicate" > "$outfile" 2>&1
}

count_matches() {
  local file="$1"

  if [ ! -s "$file" ]; then
    echo "0"
    return
  fi

  /usr/bin/grep -vc '^Timestamp' "$file" 2>/dev/null || echo "0"
}

write_section() {
  local title="$1"
  printf "\n== %s ==\n" "$title" >> "$SUMMARY_FILE"
}

echo "macOS Remote Access Check" > "$SUMMARY_FILE"
echo "Generated: $(date)" >> "$SUMMARY_FILE"
echo "Time window: last ${HOURS} hour(s)" >> "$SUMMARY_FILE"
echo "Host: $(scutil --get ComputerName 2>/dev/null || hostname)" >> "$SUMMARY_FILE"

last > "$LAST_FILE" 2>&1

run_log_query "$SSH_FILE" 'process == "sshd" OR eventMessage CONTAINS[c] "sshd" OR process == "sshd-keygen-wrapper"'
run_log_query "$SCREEN_FILE" 'process == "screensharingd" OR process == "ARDAgent" OR process == "remotemanagementd" OR eventMessage CONTAINS[c] "ScreenSharing" OR eventMessage CONTAINS[c] "screensharing" OR eventMessage CONTAINS[c] "ARDAgent" OR eventMessage CONTAINS[c] "RemoteManagement" OR eventMessage CONTAINS[c] "remotemanagement"'
run_log_query "$JAMF_FILE" 'eventMessage CONTAINS[c] "jamfRemoteAssist" OR process CONTAINS[c] "jamfRemoteAssist" OR senderImagePath CONTAINS[c] "Remote Assist" OR senderImagePath CONTAINS[c] "jamfRemoteAssist" OR eventMessage CONTAINS[c] "Remote Assist"'
run_log_query "$AUTH_FILE" 'process == "loginwindow" OR process == "opendirectoryd" OR process == "securityd" OR process == "authorizationhost" OR process == "authorizationdb" OR process == "sshd" OR eventMessage CONTAINS[c] "Authentication" OR eventMessage CONTAINS[c] "authenticated" OR eventMessage CONTAINS[c] "login"'

{
  echo "Remote Login (SSH):"
  if systemsetup -getremotelogin >/dev/null 2>&1; then
    systemsetup -getremotelogin 2>&1
  else
    echo "Unable to query with systemsetup without administrator privileges"
  fi
  echo
  echo "Sharing pane hint:"
  echo "Check System Settings > General > Sharing for Remote Login, Screen Sharing, and Remote Management"
} > "$SERVICES_FILE"

SSH_COUNT="$(count_matches "$SSH_FILE")"
SCREEN_COUNT="$(count_matches "$SCREEN_FILE")"
JAMF_COUNT="$(count_matches "$JAMF_FILE")"
AUTH_COUNT="$(count_matches "$AUTH_FILE")"

write_section "High-Level Summary"
echo "Recent login/session history saved to: $LAST_FILE" >> "$SUMMARY_FILE"
echo "SSH-related log lines: $SSH_COUNT" >> "$SUMMARY_FILE"
echo "Screen Sharing / ARD-related log lines: $SCREEN_COUNT" >> "$SUMMARY_FILE"
echo "Jamf Remote Assist-related log lines: $JAMF_COUNT" >> "$SUMMARY_FILE"
echo "Auth/login-related log lines: $AUTH_COUNT" >> "$SUMMARY_FILE"

write_section "Interpretation"

if [ "$JAMF_COUNT" -gt 0 ]; then
  echo "Jamf Remote Assist activity was detected in the selected time window." >> "$SUMMARY_FILE"
else
  echo "No Jamf Remote Assist activity was detected in the selected time window." >> "$SUMMARY_FILE"
fi

if [ "$SSH_COUNT" -gt 0 ]; then
  echo "SSH-related log entries were detected. Review $SSH_FILE for exact details." >> "$SUMMARY_FILE"
else
  echo "No clear SSH log activity was detected." >> "$SUMMARY_FILE"
fi

if [ "$SCREEN_COUNT" -gt 0 ]; then
  echo "Screen Sharing / Remote Management related entries were detected. Review $SCREEN_FILE for exact details." >> "$SUMMARY_FILE"
else
  echo "No clear Screen Sharing / Remote Management entries were detected." >> "$SUMMARY_FILE"
fi

write_section "Caveats"
echo "These checks look for evidence of remote-access tooling and related system activity." >> "$SUMMARY_FILE"
echo "A positive result does not always prove an interactive remote-control session." >> "$SUMMARY_FILE"
echo "A negative result does not guarantee that no access occurred." >> "$SUMMARY_FILE"
echo "The strongest conclusion comes from correlating these results with EDR tooling such as CrowdStrike or Jamf." >> "$SUMMARY_FILE"

write_section "Artifacts"
echo "last output: $LAST_FILE" >> "$SUMMARY_FILE"
echo "SSH logs: $SSH_FILE" >> "$SUMMARY_FILE"
echo "Screen Sharing / ARD logs: $SCREEN_FILE" >> "$SUMMARY_FILE"
echo "Jamf Remote Assist logs: $JAMF_FILE" >> "$SUMMARY_FILE"
echo "Auth/login logs: $AUTH_FILE" >> "$SUMMARY_FILE"
echo "Service status: $SERVICES_FILE" >> "$SUMMARY_FILE"

echo "Report written to: $SUMMARY_FILE"
echo "Artifacts saved in: $OUTPUT_DIR"
