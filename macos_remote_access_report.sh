#!/bin/bash

set -u

usage() {
  cat <<'EOF'
Usage: macos_remote_access_report.sh <audit-output-dir>

Reads the output from macos_remote_access_check.sh and creates:
- shareable_report.txt

Example:
  ./macos_remote_access_report.sh ./macos-access-check-20260529-140000
EOF
}

if [ "$#" -ne 1 ]; then
  usage >&2
  exit 1
fi

AUDIT_DIR="$1"

if [ ! -d "$AUDIT_DIR" ]; then
  echo "Audit output directory not found: $AUDIT_DIR" >&2
  exit 1
fi

SUMMARY_FILE="$AUDIT_DIR/summary.txt"
LAST_FILE="$AUDIT_DIR/last.txt"
SSH_FILE="$AUDIT_DIR/ssh.log"
SCREEN_FILE="$AUDIT_DIR/screen_sharing_and_ard.log"
JAMF_FILE="$AUDIT_DIR/jamf_remote_assist.log"
AUTH_FILE="$AUDIT_DIR/auth_and_login.log"
SERVICES_FILE="$AUDIT_DIR/service_status.txt"
REPORT_FILE="$AUDIT_DIR/shareable_report.txt"

require_file() {
  local file="$1"
  if [ ! -f "$file" ]; then
    echo "Missing expected file: $file" >&2
    exit 1
  fi
}

require_file "$SUMMARY_FILE"
require_file "$LAST_FILE"
require_file "$SSH_FILE"
require_file "$SCREEN_FILE"
require_file "$JAMF_FILE"
require_file "$AUTH_FILE"
require_file "$SERVICES_FILE"

extract_count() {
  local label="$1"
  /usr/bin/awk -F': ' -v key="$label" '$1 == key { print $2; exit }' "$SUMMARY_FILE"
}

extract_first_match() {
  local file="$1"
  /usr/bin/awk 'NR > 1 { print; exit }' "$file"
}

extract_last_sessions() {
  /usr/bin/awk 'NR <= 10 { print }' "$LAST_FILE"
}

SSH_COUNT="$(extract_count "SSH-related log lines")"
SCREEN_COUNT="$(extract_count "Screen Sharing / ARD-related log lines")"
JAMF_COUNT="$(extract_count "Jamf Remote Assist-related log lines")"
AUTH_COUNT="$(extract_count "Auth/login-related log lines")"

if [ -z "$SSH_COUNT" ]; then SSH_COUNT="0"; fi
if [ -z "$SCREEN_COUNT" ]; then SCREEN_COUNT="0"; fi
if [ -z "$JAMF_COUNT" ]; then JAMF_COUNT="0"; fi
if [ -z "$AUTH_COUNT" ]; then AUTH_COUNT="0"; fi

OVERALL_CONCLUSION="No clear evidence of remote access was detected in the reviewed artifacts."
CONFIDENCE="Low to Medium"

if [ "$JAMF_COUNT" -gt 0 ]; then
  OVERALL_CONCLUSION="Evidence of Jamf Remote Assist activity was detected. This is consistent with remote support tooling being launched or initialized on the Mac during the reviewed time window."
  CONFIDENCE="Medium"
elif [ "$SSH_COUNT" -gt 0 ] || [ "$SCREEN_COUNT" -gt 0 ]; then
  OVERALL_CONCLUSION="Remote-access-related log entries were detected and should be reviewed in detail."
  CONFIDENCE="Medium"
fi

{
  echo "macOS Remote Access Review"
  echo
  echo "Generated: $(date)"
  echo "Audit folder: $AUDIT_DIR"
  echo
  echo "Executive Summary"
  echo "$OVERALL_CONCLUSION"
  echo
  echo "Confidence"
  echo "$CONFIDENCE"
  echo
  echo "Observed Indicators"
  echo "- SSH-related log lines: $SSH_COUNT"
  echo "- Screen Sharing / ARD-related log lines: $SCREEN_COUNT"
  echo "- Jamf Remote Assist-related log lines: $JAMF_COUNT"
  echo "- Auth/login-related log lines: $AUTH_COUNT"
  echo
  echo "Most Relevant Example Entries"
  echo "- SSH: $(extract_first_match "$SSH_FILE")"
  echo "- Screen Sharing / ARD: $(extract_first_match "$SCREEN_FILE")"
  echo "- Jamf Remote Assist: $(extract_first_match "$JAMF_FILE")"
  echo "- Auth/login: $(extract_first_match "$AUTH_FILE")"
  echo
  echo "Recent Sessions"
  extract_last_sessions
  echo
  echo "Service Status Notes"
  cat "$SERVICES_FILE"
  echo
  echo "Caveats"
  echo "- These results indicate tool activity and related system events, not always confirmed interactive control."
  echo "- A positive result should be correlated with EDR, MDM, and administrator records."
  echo "- A negative result does not guarantee that no access occurred."
  echo
  echo "Artifacts Reviewed"
  echo "- $SUMMARY_FILE"
  echo "- $LAST_FILE"
  echo "- $SSH_FILE"
  echo "- $SCREEN_FILE"
  echo "- $JAMF_FILE"
  echo "- $AUTH_FILE"
  echo "- $SERVICES_FILE"
} > "$REPORT_FILE"

echo "Shareable report written to: $REPORT_FILE"
