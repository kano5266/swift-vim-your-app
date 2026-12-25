#!/bin/sh
# Tests/ios.sh [simulator UDID]
# The iPhone and iPad tests in an app of their own: on that simulator, or on this Mac through Catalyst. `swift test` and
# xcodebuild give a package's tests no app, and without one no scroll glides and no control's action is delivered.
set -e
cd "$(dirname "$0")/.."
case "${DEVELOPER_DIR:-$(xcode-select -p)}" in *CommandLineTools*) export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ;; esac
X=${DEVELOPER_DIR:-$(xcode-select -p)}
OUT="$PWD/.build/ios-tests"; APP="$OUT/VimYourAppTests.app"; ID=org.vimyourapp.tests
rm -rf "$OUT"; mkdir -p "$APP"
if [ -n "$1" ]; then
  export SDKROOT=iphonesimulator; SDK=$(xcrun --show-sdk-path); P=$X/Platforms/iPhoneSimulator.platform/Developer
  TARGET="$(uname -m)-apple-ios17.4-simulator"; BIN="$APP"; PLIST="$APP/Info.plist"; MORE=
else
  export SDKROOT=macosx; SDK=$(xcrun --show-sdk-path); P=$X/Platforms/MacOSX.platform/Developer
  TARGET="$(uname -m)-apple-ios17.4-macabi"; BIN="$APP/Contents/MacOS"; PLIST="$APP/Contents/Info.plist"; mkdir -p "$BIN"
  MORE="-Fsystem $SDK/System/iOSSupport/System/Library/Frameworks -I $SDK/System/iOSSupport/usr/lib/swift -L $SDK/System/iOSSupport/usr/lib/swift"
fi
# the package and its tests as one module
sed '/^@testable import VimYourApp$/d' Tests/VimYourAppTests/MobileTests.swift > "$OUT/MobileTests.swift"
xcrun swiftc -swift-version 6 -default-isolation MainActor -package-name VimYourApp -module-name VimYourAppTests \
  -suppress-warnings -target "$TARGET" -sdk "$SDK" $MORE -F "$P/Library/Frameworks" -I "$P/usr/lib" -L "$P/usr/lib" \
  -plugin-path "$X/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing" \
  -Xlinker -rpath -Xlinker "$P/Library/Frameworks" -Xlinker -rpath -Xlinker "$P/usr/lib" \
  -o "$BIN/VimYourAppTests" Sources/VimYourApp/*.swift "$OUT/MobileTests.swift" Tests/Host/main.swift
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>VimYourAppTests</string>
<key>CFBundleName</key><string>VimYourAppTests</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>UILaunchScreen</key><dict/>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer><integer>6</integer></array>
<key>UIApplicationSceneManifest</key><dict>
<key>UIApplicationSupportsMultipleScenes</key><false/>
<key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneConfigurationName</key><string>Tests</string>
<key>UISceneDelegateClassName</key><string>Scene</string>
</dict></array></dict></dict>
</dict></plist>
PLIST
codesign -s - -f "$APP" 2>/dev/null
LOG="$OUT/log.txt"
if [ -n "$1" ]; then
  xcrun simctl bootstatus "$1" -b > /dev/null
  xcrun simctl install "$1" "$APP"
  perl -e 'alarm 300; exec @ARGV' xcrun simctl launch --console-pty --terminate-running-process "$1" $ID > "$LOG" 2>&1 || true
else
  perl -e 'alarm 120; exec @ARGV' open -g -n -W -o "$LOG" --stderr "$LOG" "$APP" || true
fi
grep -E 'Test |Suite |Expectation|Fatal|→' "$LOG" | grep -v ' started\.' || cat "$LOG"
grep -q 'Test run with .* passed' "$LOG"
