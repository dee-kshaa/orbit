#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  export DEVELOPER_DIR="$(xcode-select -p)"
else
  export DEVELOPER_DIR
fi
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-module-cache"
export SWIFT_MODULE_CACHE_PATH="$ROOT/.build/swift-module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH" "$SWIFT_MODULE_CACHE_PATH"
cd "$ROOT"
DERIVED_DATA="$ROOT/.build/XcodeDerivedData"
mkdir -p "$ROOT/work"
BUILD_LOG="$ROOT/work/xcodebuild.log"
if ! xcodebuild -quiet -project "$ROOT/Orbit.xcodeproj" -scheme Orbit -configuration Release \
  -sdk macosx -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" CODE_SIGNING_ALLOWED=NO build >"$BUILD_LOG" 2>&1; then
  grep -nE 'error:|warning:|BUILD FAILED|CodeSign failed|not allowed' "$BUILD_LOG" || tail -100 "$BUILD_LOG"
  exit 1
fi

APP="$ROOT/build/Orbit.app"
rm -rf "$APP"
mkdir -p "$ROOT/build"
ditto "$DERIVED_DATA/Build/Products/Release/Orbit.app" "$APP"
xattr -cr "$APP"
# Finder can attach directory metadata to the extension bundle root during packaging;
# remove it explicitly before signing so strict verification accepts the nested bundle.
xattr -d com.apple.FinderInfo "$APP/Contents/PlugIns/OrbitFinderExtension.appex" 2>/dev/null || true
codesign --force --sign - "$APP/Contents/PlugIns/OrbitFinderExtension.appex" >/dev/null
codesign --force --sign - "$APP" >/dev/null
# File Provider/Finder can reattach FinderInfo while the nested bundle is being signed.
# Strip generated metadata from the finished bundle before the strict signature check.
VERIFY_LOG="$ROOT/work/app-verification.log"
verified=0
for attempt in 1 2 3 4 5; do
  xattr -cr "$APP"
  if bash "$ROOT/scripts/verify-app-bundle.sh" "$APP" >"$VERIFY_LOG" 2>&1; then
    cat "$VERIFY_LOG"
    verified=1
    break
  fi
  sleep 0.25
done
if [[ "$verified" -ne 1 ]]; then
  cat "$VERIFY_LOG"
  echo "App bundle verification failed after clearing generated extended attributes." >&2
  exit 1
fi
echo "Built $APP"
