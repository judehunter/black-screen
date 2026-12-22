#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p bin
stage=$(mktemp -d bin/.mac-build.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/Black Screen.app"
binary="$app/Contents/MacOS/BlackScreen"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp macos/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
xcrun clang -O2 -Wall -Wextra -fobjc-arc -mmacosx-version-min=11.0 \
    -arch arm64 -arch x86_64 macos/BlackScreen.m macos/Shortcut.m -framework Cocoa -framework Carbon -o "$binary"
lipo -verify_arch x86_64 arm64 "$binary"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --keepParent "$app" "$stage/black-screen-macos-universal.zip"
if [ -e "bin/Black Screen.app" ]; then
    mv "bin/Black Screen.app" "$stage/previous.app"
fi
mv "$app" bin/
mv "$stage/black-screen-macos-universal.zip" bin/
