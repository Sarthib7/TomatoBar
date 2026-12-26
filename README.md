<p align="center">
<img src="TomatoBar/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128"/>
<p>
 
<h1 align="center">TomatoBar</h1>
<p align="center">
<img src="https://img.shields.io/github/actions/workflow/status/Sarthib7/TomatoBar/main.yml?branch=main"/> <img src="https://img.shields.io/github/downloads/Sarthib7/TomatoBar/total"/> <img src="https://img.shields.io/github/v/release/Sarthib7/TomatoBar?display_name=tag"/>
</p>

<img
  src="screenshot.png"
  alt="Screenshot"
  width="50%"
  align="right"
/>

## Overview
Have you ever heard of Pomodoro? It's a great technique to help you keep track of time and stay on task during your studies or work. Read more about it on <a href="https://en.wikipedia.org/wiki/Pomodoro_Technique">Wikipedia</a>.

TomatoBar is a Pomodoro timer for the macOS menu bar. Work and rest intervals are configurable, sounds are optional, and notifications are actionable. The app is fully sandboxed, uses no network, and has no telemetry.

This is a fork of [ivoronin/TomatoBar](https://github.com/ivoronin/TomatoBar) with a confirm-before-switch timer flow. The differences from upstream are listed below.

Download the latest release <a href="https://github.com/Sarthib7/TomatoBar/releases/latest/">here</a>. The binary is ad-hoc signed: if macOS blocks it on first launch, right-click the app in `/Applications` and choose Open.

## Timer flow
The timer never switches between work and rest on its own.
- When work ends, the menu bar shows `Rest?` and the app pings every 5 seconds until you choose **Start rest** or **Stop**.
- When rest ends (unless "Stop after break" is on), the menu bar shows `Work?` and the app pings every 5 seconds until you choose **Start work** or **Stop**.
- **Start rest** and **Start work** are available both in the popover and as notification actions.
- During work, **Break now** skips the remaining work and starts the scheduled short or long break immediately.
- During rest, **Work now** skips the remaining rest and starts work immediately.
- There is no pause. Stop in any state returns to idle.

The Stats tab counts waiting time toward the phase that just ended: work 20 min plus 2 min of waiting counts as 22 min of work. The rest kind (short or long) is read from the event log, so Stats stays accurate when a break is skipped or extended by waiting.

Also picked from upstream pull requests: countdown label re-render fix (#118), status title update fix (#119), the Stats tab (#110), custom alert sounds and show-seconds option (#115), and zero-minute short rest (#84). The popover was widened on macOS 26+ so rows do not clip.

## Focus during work
With **Focus during work** enabled in Settings, Do Not Disturb turns on when a work interval starts and turns off when it ends, so nothing disturbs you while you work. The switch is made through the bundled `macos-focus-mode` shortcut and needs two things the first time:
1. Allow the automation prompt ("TomatoBar wants to control Shortcuts").
2. Let the Shortcuts app import the `macos-focus-mode` shortcut when the app opens it.

Because the shortcut drives the real system Focus, the state syncs to your other Apple devices the same as any Focus you turn on by hand. To silence a Mac that shares Focus with other devices, turn on "Share across devices" in System Settings → Focus.

This feature is adapted from upstream pull request #82 and adds the Apple Events entitlement to the sandbox; the app still makes no network connections.

## Lo-fi work ambience
The work interval can loop a background track instead of the clock ticking. The track is not bundled, to keep the app small. To set it up:
1. Download the loop: <a href="https://github.com/Sarthib7/TomatoBar/raw/main/Sounds/lofi-vanilla-loop.caf">lofi-vanilla-loop.caf</a>
2. Open the app, go to Sounds, and set **Play during work** to **Lo-fi beats**.
3. On the **Lo-fi beats** row, click the folder icon and pick the downloaded file.

The loop is 59 seconds of a chill lo-fi beat, cut on the bar and crossfaded at the seam, so it repeats without a gap. Any audio file works, and the volume slider next to the row sets how loud it plays during work.

## Integration with other tools
### Event log
State transitions are logged in JSON format to `~/Library/Containers/com.github.ivoronin.TomatoBar/Data/Library/Caches/TomatoBar.log`. Use this data to analyze your productivity and enrich other data sources.
### Starting and stopping the timer
TomatoBar can be controlled using `tomatobar://` URLs. To start or stop the timer from the command line, use `open tomatobar://startStop`.

## Older versions
Touch bar integration and older macOS versions (earlier than Big Sur) are supported by TomatoBar versions prior to 3.0.

## Credits and licenses
- Upstream project: [ivoronin/TomatoBar](https://github.com/ivoronin/TomatoBar)
- Timer sounds are licensed from buddhabeats
- Work ambience: "Vanilla Lofi Beat" by Seth_Makes_Sounds, [CC0](https://creativecommons.org/publicdomain/zero/1.0/) ([freesound.org/s/691510](https://freesound.org/s/691510/)), cut into a seamless loop by this fork
- "macos-focus-mode.shortcut" is from the [macos-focus-mode](https://github.com/arodik/macos-focus-mode) project, MIT license
