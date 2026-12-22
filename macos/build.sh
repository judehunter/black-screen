#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
app="bin/Black Screen.app"
binary="$app/Contents/MacOS/BlackScreen"
mkdir -p "$app/Contents/MacOS"
cp macos/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
xcrun clang -O2 -Wall -Wextra -Werror -fobjc-arc -mmacosx-version-min=11.0 \
    -arch arm64 -arch x86_64 macos/BlackScreen.m -framework Cocoa -framework Carbon -o "$binary"
lipo -verify_arch x86_64 arm64 "$binary"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --keepParent "$app" bin/black-screen-macos-universal.zip
