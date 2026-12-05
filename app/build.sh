#!/bin/bash
# Tests, builds and packages SideGrip. Needs only Apple's Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(plutil -extract CFBundleShortVersionString raw Info.plist)"
NUMBER="$(plutil -extract CFBundleVersion raw Info.plist)"
OUT="$(cd .. && pwd)/releases/$VERSION-build$NUMBER/SideGrip-$VERSION.pkg"
if [ -e "$OUT" ]; then
  echo "$VERSION build $NUMBER already exists. Raise the version and build number in Info.plist first."
  exit 1
fi
mkdir -p "$(dirname "$OUT")"
BUILD="$(mktemp -d)"   # temporary, so no leftovers stay in the project
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$BUILD/root/Applications"
CORE="Sources/Actions.swift Sources/ButtonProcessor.swift Sources/MouseDevice.swift Sources/SmoothScroller.swift Sources/AutoClicker.swift Sources/EventTap.swift"

swiftc $CORE Tests/main.swift -o "$BUILD/tests"
"$BUILD/tests"

APP="$BUILD/root"/Applications/SideGrip.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -parse-as-library -target arm64-apple-macos14.0 $CORE Sources/{Model,Views,Recorder,App}.swift -o "$APP/Contents/MacOS/SideGrip"
cp Info.plist "$APP/Contents/"
cp Resources/mouse.png Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

# Without this the installer may "update" the copy in the build folder instead of /Applications.
pkgbuild --analyze --root "$BUILD/root" "$BUILD/components.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$BUILD/components.plist"
pkgbuild --root "$BUILD/root" --component-plist "$BUILD/components.plist" --identifier local.sidegrip.pkg \
  --version "$VERSION" --scripts Installer --install-location / "$BUILD/raw.pkg" >/dev/null

# Pack it again without file owners, so the installer doesn't contain your Mac username.
mkdir "$BUILD/flat"
(cd "$BUILD/flat" && xar -xf ../raw.pkg && xar --distribution --compression none -cf "$OUT" *)
echo "Built: $OUT"
