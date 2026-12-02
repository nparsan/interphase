<p align="center">
  <img src="docs/screenshots/app-icon.png" width="88" alt="Interphase app icon with two groups of three curved chromosomes">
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

Interphase is when a cell grows and copies its DNA. The app icon shows a later step in cell division, when matching chromosome copies move apart. In the menu bar, the wider the gap, the closer you are to the end of an interval.

<p align="center">
  <img src="docs/screenshots/menu-bar-progress.svg" width="480" alt="Three enlarged views of the menu bar icon. The chromosomes start together at 25:00, separate at 12:30, and reach opposite sides by 00:01.">
</p>

- **Timer** — 25-minute focus sessions and 5- or 15-minute breaks by default. A brief visual cue marks each transition. Adjust durations, glass clarity, sounds, and shortcuts in Settings.
- **Menu bar** — click the icon to open the timer. Drag the grip to detach it, then drop it near the icon to dock it again.
- **Activity** — track a daily goal, see a year of focus time, correct a day’s sessions, and import or export CSV. Focus history stays on this Mac.

Set your daily target and turn goal confetti on or off under **Settings → Beta**.

<p>
  <img src="docs/screenshots/timer.png" width="330" alt="Interphase’s frameless timer with a segmented countdown and playback controls">
  <img src="docs/screenshots/settings.png" width="414" alt="Timer settings with editable focus and break durations and a glass clarity slider">
</p>

<img src="docs/screenshots/activity.png" width="750" alt="Activity showing the calendar of focus sessions and totals for the selected day">

## Run locally

Requires Apple Silicon and macOS 26 or later. Building from source requires Xcode with Swift 6.2 or later.

```sh
./script/build_and_run.sh
./script/build_and_run.sh --test
```

The build creates `dist/Interphase.app`. Open it and click the chromosome icon in the menu bar.

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Release packaging](RELEASING.md) · [GitHub releases](https://github.com/nparsan/interphase/releases)

Global shortcut recording uses [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts).
