#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="BetterAccent"
BUNDLE_ID="com.tomfreret.betteraccent"
BUILD_DIR=".build/release"
APP_DIR="dist/${APP_NAME}.app"

echo "Building release binary..."
swift build -c release

echo "Assembling ${APP_DIR}..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "$APP_DIR/Contents/MacOS/${APP_NAME}"

# Bundle resources (accent presets) live alongside the binary in the SPM build output
# as BetterAccent_BetterAccent.bundle — copy it into Contents/Resources so Bundle.module finds it.
if [ -d "${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle" ]; then
  cp -R "${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle" "$APP_DIR/Contents/Resources/"
fi

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

DEV_CERT="BetterAccent Dev"
if security find-certificate -c "$DEV_CERT" >/dev/null 2>&1; then
  echo "Signing with local dev certificate '$DEV_CERT'..."
  codesign --force --deep --sign "$DEV_CERT" --identifier "$BUNDLE_ID" "$APP_DIR"
  echo "Done: $APP_DIR"
else
  echo "No local dev certificate found — ad-hoc signing (run scripts/create-dev-cert.sh once to avoid re-approving permissions on every rebuild)..."
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_DIR"
  echo "Done: $APP_DIR"
fi
