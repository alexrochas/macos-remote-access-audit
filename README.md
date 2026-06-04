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
- `macos_remote_access_watch.sh`
  - Runs a lightweight polling check for newly observed remote-access-related log lines
  - Intended for scheduled execution via `launchd`
- `install_macos_remote_access_watch.sh`
  - Installs or updates a per-user `launchd` LaunchAgent for the watcher
- `uninstall_macos_remote_access_watch.sh`
  - Unloads and removes the per-user `launchd` LaunchAgent for the watcher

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

Run the lightweight watcher once:

```bash
./macos_remote_access_watch.sh
```

Run the watcher with a custom polling window:

```bash
./macos_remote_access_watch.sh --minutes 10
```

Install the watcher LaunchAgent:

```bash
./install_macos_remote_access_watch.sh
```

Uninstall the watcher LaunchAgent:

```bash
./uninstall_macos_remote_access_watch.sh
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

The watcher keeps local state outside the repo by default:

- `~/.macos-remote-access-watch/seen_events.txt`
- `~/.macos-remote-access-watch/alerts.log`

## Continuous Monitoring

The existing terminal workflow stays the same:

- Use `./macos_remote_access_check.sh` when you want a full audit folder.
- Use `./macos_remote_access_report.sh` when you want a shareable report from an audit folder.
- Use `./macos_remote_access_watch.sh` when you want lightweight continuous monitoring.

The watcher is designed for polling instead of a permanent background process:

- Run it every 5 minutes with `launchd`.
- Keep the lookback window slightly larger than the schedule, such as `--minutes 6` with a 5-minute interval.
- The script deduplicates events using `seen_events.txt`, so repeated runs only alert on newly observed log lines.

An example LaunchAgent template is included at `launchd/com.alexrocha.macos-remote-access-watch.plist`.

You can also install the LaunchAgent automatically:

```bash
./install_macos_remote_access_watch.sh
```

Example with explicit timing:

```bash
./install_macos_remote_access_watch.sh --interval-seconds 300 --minutes 6
```

Typical setup steps:

1. Copy the example plist into `~/Library/LaunchAgents/`.
2. Replace `/ABSOLUTE/PATH/TO/macos_remote_access_watch.sh` with the real script path.
3. Load it with `launchctl load ~/Library/LaunchAgents/com.alexrocha.macos-remote-access-watch.plist`.

Or use `./install_macos_remote_access_watch.sh` to create and load the LaunchAgent automatically.

When new remote-access-related log entries are found, the watcher:

- writes them to `~/.macos-remote-access-watch/alerts.log`
- records them in `seen_events.txt` to avoid duplicate alerts
- sends a macOS notification unless `--no-notify` is used

The watcher does not create the same audit folder structure as `macos_remote_access_check.sh`, but it does keep an alert history you can review later:

- `~/.macos-remote-access-watch/alerts.log` contains previously detected alert entries with timestamps
- `~/.macos-remote-access-watch/seen_events.txt` contains the deduplication state for events that were already observed

## Unload Or Remove

To stop the scheduled watcher without deleting anything:

```bash
launchctl unload ~/Library/LaunchAgents/com.alexrocha.macos-remote-access-watch.plist
```

Or use:

```bash
./uninstall_macos_remote_access_watch.sh
```

To remove the LaunchAgent completely:

```bash
launchctl unload ~/Library/LaunchAgents/com.alexrocha.macos-remote-access-watch.plist
rm ~/Library/LaunchAgents/com.alexrocha.macos-remote-access-watch.plist
```

To also remove the watcher state and alert history:

```bash
rm -rf ~/.macos-remote-access-watch
```

Or use:

```bash
./uninstall_macos_remote_access_watch.sh --remove-state
```

## Notes

- A positive result indicates relevant tool or system activity, but may not always prove full interactive remote control.
- A negative result does not guarantee that no access occurred.
- For higher confidence, correlate the output with EDR and MDM tools such as CrowdStrike Falcon or Jamf.

## Suggested Next Steps

1. Create a Git repository in this folder.
2. Add a license if you plan to publish it publicly.
3. Add sample outputs or screenshots if you want to make the repo easier to understand.
