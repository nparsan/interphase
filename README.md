<p align="center">
  <img src="docs/screenshots/app-icon.png" width="88" alt="Interphase app icon showing chromatids separating during anaphase">
</p>

<h1 align="center">Interphase</h1>

<p align="center">A quiet Pomodoro timer for your Mac.</p>

<p align="center">
  <a href="https://github.com/nparsan/interphase/releases/latest"><img src="docs/badges/version.svg" width="185" alt="Download Interphase for Apple Silicon"></a>
</p>

<p align="center">
  <a href="#run-locally"><img src="docs/badges/macos.svg" alt="macOS 26+ on Apple Silicon"></a>
  <a href="https://github.com/nparsan/interphase/actions/workflows/macos.yml"><img src="https://github.com/nparsan/interphase/actions/workflows/macos.yml/badge.svg?branch=main&amp;event=push" alt="macOS CI"></a>
  <a href="LICENSE"><img src="docs/badges/license.svg" alt="MIT License"></a>
</p>

Interphase takes its name from the cell cycle. The app icon depicts anaphase, and the chromosomes in the menu bar line up and pull apart as your timer runs.

Focus history stays on this Mac.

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
