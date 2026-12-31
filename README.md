# Xelapse

[日本語](README.ja.md) | [简体中文](README.zh-CN.md)

Xelapse is a macOS menu bar app for tracking time by project.

## Screenshots

<img src="Documentation/Images/en/dashboard.png" alt="Dashboard showing tracked time for the month" width="720">

<img src="Documentation/Images/en/menu-bar.png" alt="Menu bar window for selecting a project and starting a timer" width="378">

- macOS 14 or later
- All data is stored locally

## Features

- Start and stop timers from the menu bar, track multiple projects concurrently, or start from an earlier time.
- Automatically stop running timers after a period of inactivity and exclude idle time from your records.
- Add work notes to records and edit them from the list or monthly timeline.
- Review monthly tracked time and export reports as CSV files.
- Manage projects and configure idle detection, launch at login, display language, and other preferences.
- Back up all projects, records, work notes, and settings to a single file, and restore them from it.

## Privacy

Your records stay on your Mac and are never sent elsewhere. Idle detection does not capture your input; it only checks the time since the last keyboard or mouse event. Accessibility and Input Monitoring permissions are not required.

## Installation

Download `Xelapse-vX.Y.Z.zip` from the [latest release](https://github.com/HappyOnigiri/Xelapse/releases/latest), extract it, and move `Xelapse.app` to `/Applications`.

The app uses an ad-hoc signature and is not notarized by Apple. The first time you open it, macOS may block it because the developer cannot be verified. After trying to open the app, go to **System Settings > Privacy & Security**, scroll down to Security, and click **Open Anyway**. See [Apple's instructions for opening an app from an unknown developer](https://support.apple.com/guide/mac-help/mh40616/mac).

### Build from source

Building from source requires Xcode and XcodeGen. Install XcodeGen with Homebrew:

```sh
brew install xcodegen
```

Clone the repository and build the app in `/Applications`:

```sh
git clone https://github.com/HappyOnigiri/Xelapse.git
cd Xelapse
make install
```

`make install` replaces an existing `/Applications/Xelapse.app` and creates a small wrapper script at `~/.local/bin/xelapse` for the command-line interface. Set `BIN_DIR` to use a different directory, for example `make install BIN_DIR="$HOME/bin"`.

### Command-line interface

The app binary also works as a read-only command that prints your data as JSON, or as CSV for `xelapse daily-csv`. It reads the same data as the app, never changes it, and does not stop running timers.

If you installed from the zip, create the wrapper script yourself. `rm -f` removes an existing `~/.local/bin/xelapse` first, so move that file away beforehand if it is not from Xelapse.

```sh
mkdir -p ~/.local/bin
rm -f ~/.local/bin/xelapse
cat > ~/.local/bin/xelapse <<'EOF'
#!/bin/sh
# Xelapse CLI wrapper
exec "/Applications/Xelapse.app/Contents/MacOS/Xelapse" "$@"
EOF
chmod +x ~/.local/bin/xelapse
```

Use a script, not a symbolic link: when started through a link, the app cannot find its own bundle (`Bundle.main`) and does not read the app's settings, so `lastHeartbeat` in `xelapse status` comes out as null and the header row of `xelapse daily-csv` is not printed correctly.

| Command | Output |
| --- | --- |
| `xelapse projects` | All projects |
| `xelapse status` | Running timers and their start times |
| `xelapse logs [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | Records in the date range (today by default) |
| `xelapse report [--from YYYY-MM-DD] [--to YYYY-MM-DD]` | Total time per project and per work note |
| `xelapse daily-csv [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--project NAME\|UUID]` | CSV of tracked hours and work notes per day, the same as **Daily CSV** in the dashboard |
| `xelapse doctor` | Which data store the command reads |

To save the CSV to a file, redirect the output, for example `xelapse daily-csv --from 2025-01-01 --to 2025-01-31 > daily.csv`.

Dates are in Japan Standard Time. Run `xelapse help` for output fields, defaults, and exit codes.

## Contributing

Please use [Issues](https://github.com/HappyOnigiri/Xelapse/issues) for bug reports and feature requests, and submit changes as pull requests.

Before opening a pull request, install SwiftLint and verify that `make ci` succeeds:

```sh
brew install swiftlint
make ci
```

## License

Released under the [MIT License](LICENSE).
