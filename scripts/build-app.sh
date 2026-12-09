#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="Stopwatch 3D"
APP_BUNDLE="$ROOT_DIR/build/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Compiling Metal shaders..."
mkdir -p "$ROOT_DIR/build/shader-tmp"
xcrun -sdk macosx metal -c "$ROOT_DIR/Sources/Stopwatch3D/Resources/OceanShaders.metal" \
  -o "$ROOT_DIR/build/shader-tmp/OceanShaders.air"
xcrun -sdk macosx metallib "$ROOT_DIR/build/shader-tmp/OceanShaders.air" \
  -o "$ROOT_DIR/build/shader-tmp/default.metallib"

echo "==> Building release binary..."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/Stopwatch3D"

echo "==> Generating app icon..."
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ROOT_DIR/build/shader-tmp/AppIcon.icns"

echo "==> Assembling $APP_NAME.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Stopwatch3D"
cp "$ROOT_DIR/build/shader-tmp/default.metallib" "$RESOURCES_DIR/default.metallib"
cp "$ROOT_DIR/build/shader-tmp/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Copy SwiftPM resource bundle if generated alongside the binary
if [ -d "$BIN_DIR/Stopwatch3D_Stopwatch3D.bundle" ]; then
  cp -R "$BIN_DIR/Stopwatch3D_Stopwatch3D.bundle" "$RESOURCES_DIR/"
fi

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Stopwatch 3D</string>
    <key>CFBundleExecutable</key>
    <string>Stopwatch3D</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.stephenjayakar.stopwatch3d</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Stopwatch 3D</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing $APP_NAME.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
rm -rf "$ROOT_DIR/build/shader-tmp"

echo "Built: $APP_BUNDLE"
