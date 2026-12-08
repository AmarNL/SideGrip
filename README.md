# SideGrip

> **Guide & Preview:** [amarnl.github.io/guides/sidegrip.html](https://amarnl.github.io/guides/sidegrip.html) · **Hub:** [amarnl.github.io](https://amarnl.github.io/)

A Mac app that lets you choose what the buttons on an Evoluent VerticalMouse do.

![The Buttons page](docs/buttons.png)

## A good mouse needs a good app

There was nothing wrong with my mouse. The problem was its app. It was made in 2018 for Intel Macs, and my Mac can't run its driver.

A good mouse shouldn't end up in a drawer because of old software. So the app was rebuilt from scratch for today's Macs, with all six buttons and new functions the old one never had.

The mouse was always good. Now its app is too.

*Amar Rassam*

## What it does

- Set each of the six buttons to a click, a shortcut, a media key, F1 to F12, an app and more
- Hold one button to give four others a second action
- Set pointer and wheel speed for this mouse only
- See every button press on the Diagnostics page, and copy a report

These functions are off until you turn them on:

![The Functions page](docs/functions.png)

- Tap or hold, drag lock, gestures, hold to scroll and slow pointer
- Click lock (hold the left button for a second to keep it held) and auto click (clicks when the pointer stops)
- Run Apple Shortcuts and type saved text
- Different buttons for each app
- Smooth, smart (further when rolled quickly), reversed or sideways scrolling, or use the wheel for volume or zoom
- Ignore accidental repeat clicks
- Pause in chosen apps

## What you need

- A Mac with Apple Silicon and macOS 14 or later (tested on macOS 27.2.1)
- An Evoluent VerticalMouse with six buttons (USB product ID 401, 402, 405, 406 or 407: VerticalMouse 4, VerticalMouse 5 and VerticalMouse D; tested with 407). The five-button VerticalMouse C isn't supported.

## Install

1. Download the latest `.pkg` from **Releases** and open it.
2. macOS will say it can't check the app, because it isn't signed with an Apple developer certificate. Go to **System Settings → Privacy & Security** and click **Open Anyway**.
3. In SideGrip, click **Allow…** and turn on SideGrip under Accessibility. It needs this to change what the buttons do.

You have to allow Accessibility again after each update.

## Uninstall

Quit SideGrip from the menu bar, then delete it from Applications.

## Build it yourself

You need Apple's Command Line Tools, not the full Xcode.

```bash
app/build.sh
```

This runs the tests and puts the installer in `releases`. Raise the version and build number in `app/Info.plist` first.

[HANDOVER.md](HANDOVER.md) explains how the app works, how to release a new version, and what was decided along the way.

## Good to know

- Nothing you do is sent anywhere. Settings stay on your Mac.
- Saved text isn't protected, so don't use it for passwords.
- SideGrip uses an undocumented macOS feature to tell your mouse from others. A macOS update could stop the button changes working.

## Based on

SideGrip follows how Evoluent VerticalMouse Device Controller 1.4.1 worked. That software belongs to Evoluent, so it isn't included here. Evoluent says it [no longer supplies Mac software](https://evoluent.com/support/download/).

## Versions

See the [changelog](CHANGELOG.md) and the [release log](RELEASES.md).

SideGrip isn't made or supported by Evoluent. Evoluent and VerticalMouse are names that belong to Evoluent.
