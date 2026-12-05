# SideGrip

A Mac menu bar app that changes what the buttons on an Evoluent VerticalMouse do. Read `HANDOVER.md` first: it explains how the app works, how to build and release it, and what was decided.

## Rules

- Build and test with `app/build.sh`. It needs only Apple's Command Line Tools, not Xcode. Raise the version and build number in `app/Info.plist` first.
- SwiftUI's `@State` doesn't compile without full Xcode. Use the `Local<T>` class in `Views.swift`.
- Never reuse or renumber an action ID in `Actions.swift`. They're saved in people's settings.
- New optional functions start off, with their own switch on the Functions page.
- Never commit or upload anything from `evoluent-originals/`, or code decompiled from Evoluent's software.
- Installers go on the GitHub Releases page, not in Git. Update `CHANGELOG.md` and `RELEASES.md` with each release.
- Commit as `Amar Rassam <88061124+AmarNL@users.noreply.github.com>`. Don't add AI co-author or "Generated with" lines to commits or pull requests.
- Installing, the Accessibility permission and pushing to GitHub need Amar's OK first.
