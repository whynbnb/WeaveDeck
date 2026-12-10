#!/bin/zsh
# Build WeaveDeck with SPM, wrap it as a minimal .app, then launch.
# Bare `swift run` binaries often mis-place NSStatusItem on modern macOS;
# packaging as .app matches the Xcode/runtime behavior more closely.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"
PRODUCT="WeaveDeck"
BUNDLE_ID="me.whynbnb.WeaveDeck"

case "$CONFIG" in
  debug|Debug)
    SWIFT_CONFIG="debug"
    ;;
  release|Release)
    SWIFT_CONFIG="release"
    ;;
  *)
    echo "usage: $0 [debug|release]" >&2
    exit 2
    ;;
esac

echo "==> swift build ($SWIFT_CONFIG)"
if [[ "$SWIFT_CONFIG" == "release" ]]; then
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
else
  swift build
  BIN_DIR="$(swift build --show-bin-path)"
fi

# Always resolve the real output dir. Previously this was hardcoded to
# .build/arm64-apple-macosx/<config>, which could silently package a stale
# binary when SwiftPM used a different scratch path (e.g. .build/out/...).
BIN="$BIN_DIR/$PRODUCT"
if [[ ! -x "$BIN" ]]; then
  echo "error: binary not found: $BIN" >&2
  exit 1
fi

APP_DIR="$BIN_DIR/$PRODUCT.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"
PLIST_SRC="$ROOT/App/Info.plist"
PLIST_DST="$APP_DIR/Contents/Info.plist"

echo "==> package $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN" "$MACOS_DIR/$PRODUCT"
chmod +x "$MACOS_DIR/$PRODUCT"

# App icon (rounded 1024 artwork -> .icns). Copied to the bundle root so
# CFBundleIconFile can find it.
ICON_SRC="$ROOT/Sources/WeaveDeck/Resources/AppIcon.icns"
if [[ -f "$ICON_SRC" ]]; then
  cp "$ICON_SRC" "$RES_DIR/AppIcon.icns"
fi

# Materialize Info.plist without Xcode build variables.
/usr/bin/plutil -convert xml1 -o "$PLIST_DST" -- - <<EOF
{
  "CFBundleDevelopmentRegion": "en",
  "CFBundleDisplayName": "WeaveDeck",
  "CFBundleExecutable": "$PRODUCT",
  "CFBundleIdentifier": "$BUNDLE_ID",
  "CFBundleIconFile": "AppIcon",
  "CFBundleInfoDictionaryVersion": "6.0",
  "CFBundleName": "WeaveDeck",
  "CFBundlePackageType": "APPL",
  "CFBundleShortVersionString": "1.0",
  "CFBundleVersion": "1",
  "LSApplicationCategoryType": "public.app-category.developer-tools",
  "LSMinimumSystemVersion": "15.0",
  "LSUIElement": false,
  "NSAppleEventsUsageDescription": "WeaveDeck needs Apple Events to open projects in Terminal and iTerm.",
  "NSHighResolutionCapable": true,
  "NSHumanReadableCopyright": "Copyright © 2026 0x574859. MIT License.",
  "NSPrincipalClass": "NSApplication"
}
EOF

# Ad-hoc sign so LaunchServices treats it as a local app.
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "==> launch"
# Replace any running instance so the freshly built binary is what launches
# (`open -n` previously spawned extra copies and `open` alone could activate
# a stale one).
osascript -e 'tell application "WeaveDeck" to quit' >/dev/null 2>&1 || true
pkill -f "$PRODUCT.app/Contents/MacOS/$PRODUCT" 2>/dev/null || true
sleep 1
exec open "$APP_DIR"
