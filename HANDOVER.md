# SideGrip handover

Everything you need to keep working on SideGrip without the chat it was made in. Last updated 5 December 2026, at version 3.0.1 (build 4).

## Where things stand

- **Version 3.0.1 (build 4)** is the latest. It's installed on Amar's Mac, running, and published on [GitHub](https://github.com/AmarNL/SideGrip/releases).
- **All four versions** (2.0, 2.1, 3.0, 3.0.1) are on the Releases page, each with its installer. The source code here is for 3.0.1 only.
- **Tested on a real mouse:** the six buttons, the secondary functions, pointer and wheel speed, the permission flow, updating from older versions, and keeping settings.
- **Not tested with real button presses:** the functions added in 3.0 (tap or hold, drag lock, gestures, hold to scroll, smooth scrolling, Shortcuts, saved text, pause in apps, Dock icon). They pass the automatic checks. Try them one at a time.
- **Nothing is waiting to be done.** The ideas that were left out are listed under [Ideas not done](#ideas-not-done).

## What's in this folder

| Item | What it is | On GitHub |
|---|---|---|
| `README.md` | What SideGrip is, the story, install steps | Yes |
| `CHANGELOG.md` | What changed in each version | Yes |
| `RELEASES.md` | Version, build, date, size and checksum of every installer | Yes |
| `HANDOVER.md` | This file | Yes |
| `CLAUDE.md` | Short rules for AI assistants that work on the project | Yes |
| `app/` | The source code, tests, artwork and build script | Yes |
| `docs/` | Screenshots used in the README | Yes |
| `releases/` | Every installer, sorted by version and build | No, they go on the Releases page |
| `evoluent-originals/` | Evoluent's own installers (Mac 1.4.1, Mac 1.1.0 and Windows 6.0.9.3) | **No, never.** They belong to Evoluent |

## How it works

SideGrip is a menu bar app in Swift and SwiftUI. It needs no driver: macOS already recognises the mouse, and SideGrip changes its clicks as they pass by.

| File | What it does |
|---|---|
| `App.swift` | Starts the app, the menu bar icon and its menu, and the settings window |
| `Model.swift` | Settings, saving, the Accessibility permission, open at login, import and export, diagnostics |
| `Views.swift` | The pages: Buttons, Functions, General, Diagnostics and About |
| `Recorder.swift` | Records a keyboard shortcut for a button |
| `Actions.swift` | Every button action, the optional functions, and the settings format |
| `ButtonProcessor.swift` | Decides what each press means. It makes no system calls, so the tests can run it alone |
| `EventTap.swift` | Catches mouse events on its own thread, and posts clicks, keys, scrolling and media keys |
| `MouseDevice.swift` | Finds the Evoluent mouse, sets its speed, and tells its clicks apart from other mice |
| `SmoothScroller.swift` | Spreads one wheel click over several small movements |
| `AutoClicker.swift` | When auto click should click, and how much further a quick wheel click scrolls (smart scrolling) |

**Telling this mouse apart from others.** macOS doesn't officially say which device an event came from. SideGrip looks up two undocumented functions while running, `CGEventCopyIOHIDEvent` and `IOHIDEventGetSenderID`, and checks the sender's vendor and product ID. If a macOS update removes them, SideGrip changes nothing instead of changing every mouse. That's the biggest risk for the future.

**The mouse.** Vendor ID `0x1a7c`, product IDs `0x191`, `0x192`, `0x195`, `0x196` and `0x197` (401, 402, 405, 406 and 407; 405 and 406 are the VerticalMouse 5, right and left hand). Amar's mouse is 407. The five-button VerticalMouse C isn't supported. The mouse doesn't accept commands from the Mac, so DPI, lights and battery level aren't possible.

**Button numbers.** macOS numbers the buttons differently from Evoluent's diagrams:

| Evoluent button | 1 | 2 | 3 | 4 (wheel) | 5 | 6 |
|---|---|---|---|---|---|---|
| macOS button | 0 | 2 | 1 | 4 | 3 | 5 |
| Default action | Left click | Double click | Right click | Forward | Back | Secondary functions |

Holding button 6 gives buttons 1 to 4 a second action.

**Speed.** Pointer and wheel speed are set on this mouse only, with `HIDMouseAcceleration` and `HIDMouseScrollAcceleration`. The ten speed steps are the old driver's. The original speeds come back when SideGrip quits.

**Settings.** Saved as JSON under the key `config` in the app's preferences (`local.sidegrip`). Settings from VerticalMouse 2.0 and 2.1 (`local.verticalmouse`) are moved over once. Action IDs are saved in people's settings, so **never reuse or renumber one**. IDs below 100 come from the old driver; new ones start at 100. SideGrip-X for Windows and Linux uses the same IDs. Its Run action (148) has no Mac match, so loading settings turns it into Spotlight (142, see `Actions.sameAs`).

**Optional functions.** Every function on the Functions page starts off, and has its own switch. Amar chose this.

## Build and release

You only need Apple's Command Line Tools. Full Xcode isn't needed.

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `app/Info.plist`. The build stops if that version already exists.
2. Run `app/build.sh`. It runs the automatic checks, builds the app, and puts the installer in `releases/<version>-build<number>/`.
3. Install it and check it with the real mouse (see [Testing](#testing)).
4. Add the version to `CHANGELOG.md`, and its size and checksum to `RELEASES.md` (`shasum -a 256 SideGrip-<version>.pkg`).
5. Commit and push, then publish the installer:

```bash
gh release create v<version> releases/<version>-build<number>/SideGrip-<version>.pkg --title "SideGrip <version>" --notes "<what changed>"
```

Download it again from GitHub and check that the checksum matches.

**What the build takes care of:**
- The app is signed ad hoc, so it isn't signed with an Apple developer certificate. People see a warning when they first open it, and the README explains what to do.
- The installer is repacked without file owners, so it doesn't contain the Mac username of whoever built it.
- The installer always puts the app in `/Applications`. Otherwise macOS may "update" another copy it finds, such as one in a build folder.
- `app/Installer/preinstall` closes SideGrip, and removes the old VerticalMouse app, because two copies would handle every click twice.
- `app/Installer/postinstall` opens SideGrip again for the person at the screen.

**Artwork.** `app/Artwork/draw.swift` draws the app icon and the numbered mouse picture. Run it from the `app` folder:

```bash
swiftc Artwork/draw.swift -o /tmp/draw && /tmp/draw Resources
```

## Testing

- **Automatic:** `app/build.sh` runs `app/Tests/main.swift` first and stops if any check fails. The checks cover the button logic, the functions, scrolling, saved text, and loading settings from older versions. With the mouse plugged in, they also set its speed, put it back, and check that macOS can still tell which mouse a click came from.
- **With the mouse:** open **Diagnostics…** from the menu bar icon and press each button. Each press shows its number and action. **Copy Report** copies everything as text, which is the fastest way to report a problem.

## Known problems and fixes

- **The permission switch is on, but SideGrip still asks for it.** macOS ties Accessibility to one exact build, so after an update the old switch no longer counts. **Allow…** clears SideGrip's own entry first (`tccutil reset Accessibility local.sidegrip`) and asks again. You have to allow it once after every update.
- **The app shows a blank icon in Applications.** macOS remembers an old copy. Register the installed app again and restart the Dock:

```bash
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/SideGrip.app && killall Dock
```

  If it's still blank, log out and back in.
- **The button changes stop working after a macOS update.** Check Diagnostics. If presses aren't traced to the mouse, the two undocumented functions above have probably changed.

## How it was made

- The original **Evoluent VerticalMouse Device Controller 1.4.1** (2018) was for Intel Macs, with a kernel driver that Apple Silicon Macs can't load. It can't be fixed, so SideGrip was written from scratch.
- The old driver, its background app and its settings pane were decompiled with **Ghidra 12.2**. That gave the default buttons, the action list with its key codes, the speed steps and the button numbering. The decompiled code was deleted afterwards, because it's Evoluent's. To look again, unpack the installer in `evoluent-originals/` and open the files in Ghidra, which is still installed with Homebrew (`ghidra` and `openjdk@25`, about 1.15 GB).
- **Version history:** VerticalMouse 2.0 and 2.1, then the new name SideGrip in 3.0. 3.0.1 only replaced Evoluent's photo of the mouse with our own drawing.
- **Choices Amar made:** the name SideGrip, icon A (the mouse), the story on the About page, and every new function off until it's turned on.
- **The older installers on GitHub are clean copies.** They have our drawing instead of Evoluent's photo, and no Mac username.

## Rules for this project

- **Never upload Evoluent's software,** or code decompiled from it. Link to [Evoluent's download page](https://evoluent.com/support/download/) instead.
- **Commit as Amar Rassam** with the GitHub no-reply address, `88061124+AmarNL@users.noreply.github.com`, so his own email stays private.
- **Don't add AI co-author lines** (such as "Co-Authored-By: Claude") to commits or pull requests. Amar had them removed from all his projects.
- **No license yet.** People can read the code but may not reuse it. MIT is a common choice if Amar wants to allow that.

## Ideas not done

- **Left-handed layout** and **break reminders:** offered for 3.0, and Amar chose to leave them out.
- **Apple signing and notarization:** would remove the warning on first open. It needs a paid Apple Developer account.
- **Test the 3.0 functions** with real button presses.

## Tools on this Mac

- Apple's Command Line Tools, macOS 27.2 on Apple Silicon.
- GitHub CLI (`gh`), signed in as AmarNL.
- Ghidra 12.2 and Java (`openjdk@25`), from Homebrew. Only needed to look at the old Evoluent software again.
