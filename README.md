<p align="center">
  <img src="docs/screenshots/app-icon.png" width="88" alt="Interphase app icon with two groups of three curved chromosomes">
</p>

<h1 align="center">Interphase</h1>

<p align="center">A Pomodoro timer for the Mac menu bar, inspired by cells in mitosis.</p>

<p align="center">
  <a href="https://github.com/nparsan/interphase/releases/latest"><img src="docs/badges/version.svg" width="185" alt="Download Interphase for Apple Silicon"></a>
</p>

<p align="center">
  <a href="#install"><img src="docs/badges/macos.svg" alt="macOS 26+ on Apple Silicon"></a>
  <a href="https://github.com/nparsan/interphase/actions/workflows/macos.yml"><img src="https://github.com/nparsan/interphase/actions/workflows/macos.yml/badge.svg?branch=main&amp;event=push" alt="macOS CI"></a>
  <a href="LICENSE"><img src="docs/badges/license.svg" alt="MIT License"></a>
</p>

<p align="center">
  <img src="docs/screenshots/menu-bar-progress.svg" width="480" alt="Three enlarged views of the menu bar icon. The chromosomes start together at 25:00, separate at 12:30, and reach opposite sides by 00:01.">
</p>

## How it works

- click the menu bar icon to open the timer
- right-click the icon for timer controls, Activity, Settings, and Quit
- focus for 25 minutes, break for 5, and take 15 after every fourth session
- the chromosomes in the icon pull apart as the timer runs down, and a sound plays when it ends
- drag the timer by its grip to keep it on screen; drop it near the icon to dock it
- Activity shows a year of focus time; history stays on your Mac and exports to CSV
- set a daily goal, with or without confetti, in **Settings → Beta**
- durations, sounds and shortcuts are in Settings

<p>
  <img src="docs/screenshots/timer.png" width="330" alt="Interphase’s frameless timer with a segmented countdown and playback controls">
  <img src="docs/screenshots/settings.png" width="414" alt="Timer settings with editable focus and break durations and a glass clarity slider">
</p>

<img src="docs/screenshots/activity.png" width="750" alt="Activity showing the calendar of focus sessions and totals for the selected day">

## Install

Download the DMG from the [latest release](https://github.com/nparsan/interphase/releases/latest). Requires macOS 26 and Apple Silicon.

## Build

Needs Xcode with Swift 6.2 or later.

```sh
./script/build_and_run.sh          # builds dist/Interphase.app and opens it
./script/build_and_run.sh --test
```

[Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Releasing](RELEASING.md)

Shortcut recording uses [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts).
