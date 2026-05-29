# macOS Remote Access Audit

Small shell scripts to help check a macOS machine for signs of recent remote-access activity.

The project currently checks for:
- SSH activity
- Screen Sharing / Apple Remote Desktop / Remote Management activity
- Jamf Remote Assist activity
- login and authentication related events

## Files

- `macos_remote_access_check.sh`
  - Runs the raw local checks
  - Saves log artifacts and a basic summary
- `macos_remote_access_report.sh`
  - Reads the output of the check script
  - Produces a cleaner shareable report

## Requirements

- macOS
- access to the built-in `log`, `last`, and standard shell tools

No extra dependencies are required.

## Usage

Run the audit:

```bash
./macos_remote_access_check.sh
```

Run with a custom time window:

```bash
./macos_remote_access_check.sh --hours 48
```

Run with a custom output directory:

```bash
./macos_remote_access_check.sh --output-dir ./audit-output
```

Generate a shareable report from an audit run:

```bash
./macos_remote_access_report.sh ./audit-output
```

## Output

The audit script creates a folder containing:

- `summary.txt`
- `last.txt`
- `ssh.log`
- `screen_sharing_and_ard.log`
- `jamf_remote_assist.log`
- `auth_and_login.log`
- `service_status.txt`

The report script adds:

- `shareable_report.txt`

## Notes

- A positive result indicates relevant tool or system activity, but may not always prove full interactive remote control.
- A negative result does not guarantee that no access occurred.
- For higher confidence, correlate the output with EDR and MDM tools such as CrowdStrike Falcon or Jamf.

## Suggested Next Steps

1. Create a Git repository in this folder.
2. Add a license if you plan to publish it publicly.
3. Add sample outputs or screenshots if you want to make the repo easier to understand.
