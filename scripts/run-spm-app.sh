#!/bin/zsh
# Build SwiftVibe with SPM, wrap it as a minimal .app, then launch.
# Bare `swift run` binaries often mis-place NSStatusItem on modern macOS;
# packaging as .app matches the Xcode/runtime behavior more closely.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG="${1:-debug}"
PRODUCT="SwiftVibe"
BUNDLE_ID="com.swiftvibe.app"

case "$CONFIG" in
  debug|Debug)
    SWIFT_CONFIG="debug"
    BUILD_DIR="$ROOT/.build/arm64-apple-macosx/debug"
    ;;
  release|Release)
    SWIFT_CONFIG="release"
    BUILD_DIR="$ROOT/.build/arm64-apple-macosx/release"
    ;;
  *)
    echo "usage: $0 [debug|release]" >&2
    exit 2
    ;;
esac

echo "==> swift build ($SWIFT_CONFIG)"
if [[ "$SWIFT_CONFIG" == "release" ]]; then
  swift build -c release
else
  swift build
fi

BIN="$BUILD_DIR/$PRODUCT"
if [[ ! -x "$BIN" ]]; then
  # Fallback for non-arm64 layout
  BIN="$(swift build ${SWIFT_CONFIG:+-c $SWIFT_CONFIG} --show-bin-path)/$PRODUCT"
fi
if [[ ! -x "$BIN" ]]; then
  echo "error: binary not found: $BIN" >&2
  exit 1
fi

APP_DIR="$BUILD_DIR/$PRODUCT.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"
PLIST_SRC="$ROOT/App/Info.plist"
PLIST_DST="$APP_DIR/Contents/Info.plist"

echo "==> package $APP_DIR"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"
cp "$BIN" "$MACOS_DIR/$PRODUCT"
chmod +x "$MACOS_DIR/$PRODUCT"

# Materialize Info.plist without Xcode build variables.
/usr/bin/plutil -convert xml1 -o "$PLIST_DST" -- - <<EOF
{
  "CFBundleDevelopmentRegion": "en",
  "CFBundleDisplayName": "SwiftVibe",
  "CFBundleExecutable": "$PRODUCT",
  "CFBundleIdentifier": "$BUNDLE_ID",
  "CFBundleInfoDictionaryVersion": "6.0",
  "CFBundleName": "SwiftVibe",
  "CFBundlePackageType": "APPL",
  "CFBundleShortVersionString": "1.0.0",
  "CFBundleVersion": "1",
  "LSApplicationCategoryType": "public.app-category.developer-tools",
  "LSMinimumSystemVersion": "13.0",
  "LSUIElement": false,
  "NSAppleEventsUsageDescription": "SwiftVibe needs Apple Events to open projects in Terminal and iTerm.",
  "NSHighResolutionCapable": true,
  "NSPrincipalClass": "NSApplication"
}
EOF

# Ad-hoc sign so LaunchServices treats it as a local app.
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "==> launch"
exec open -n "$APP_DIR"
