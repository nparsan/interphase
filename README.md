# Interphase

[![Download Interphase](docs/badges/version.svg)](https://github.com/nparsan/interphase/releases/latest)
[![macOS 26+ on Apple Silicon](docs/badges/macos.svg)](#run-locally)
[![macOS CI](https://github.com/nparsan/interphase/actions/workflows/macos.yml/badge.svg?branch=main&event=push)](https://github.com/nparsan/interphase/actions/workflows/macos.yml)
[![MIT License](docs/badges/license.svg)](LICENSE)

A quiet Pomodoro timer for your Mac. It lives in the menu bar and keeps your focus history on this Mac.

- **Timer** — 25-minute focus sessions and 5- or 15-minute breaks by default. Change durations, sounds, and global shortcuts in Settings.
- **Menu bar** — click the icon to open the timer. Drag the grip to detach it, then drop it near the icon to dock it again.
- **Activity** — track a daily goal, see a year of focus time, correct a day’s sessions, and import or export CSV.

Set your daily target and turn goal confetti on or off under **Settings → Beta**.

<p>
  <img src="docs/screenshots/timer.png" width="330" alt="Interphase’s frameless menu bar timer at 25 minutes">
  <img src="docs/screenshots/settings.png" width="414" alt="Interphase settings with Timer, Sound, Keys, and Beta tabs">
</p>

<img src="docs/screenshots/activity.png" width="750" alt="Interphase Activity with a populated calendar, weekly totals, and a completed daily goal">

## Run locally

Requires Apple Silicon and macOS 26 or later. Building from source requires Xcode with Swift 6.2 or later.

```sh
./script/build_and_run.sh
./script/build_and_run.sh --test
```

The build creates `dist/Interphase.app`. Open it and look for the timer icon in the menu bar.

[Changelog](CHANGELOG.md) · [Release packaging](RELEASING.md) · [GitHub releases](https://github.com/nparsan/interphase/releases)

Global shortcut recording uses [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts).
