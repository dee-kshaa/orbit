#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/build/Orbit.app}"
INFO="$APP/Contents/Info.plist"

test -d "$APP"
test -f "$INFO"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$INFO")" = "APPL"
EXECUTABLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$INFO")"
test -n "$EXECUTABLE"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO")" = "com.orbit.launcher"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO")" = "2"
test "$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$INFO")" = "14.0"
EXECUTABLE_PATH="$APP/Contents/MacOS/$EXECUTABLE"
test -f "$EXECUTABLE_PATH"
test -x "$EXECUTABLE_PATH"
file "$EXECUTABLE_PATH" | grep -q 'Mach-O universal binary'
lipo "$EXECUTABLE_PATH" -verify_arch arm64 x86_64
codesign --verify --deep --strict "$APP"
echo "Verified app bundle: $APP ($EXECUTABLE)"
