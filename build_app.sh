#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

echo "Building Sur Music (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/AppleMusicClone"
APP_DIR="$SCRIPT_DIR/Sur Music.app"

rm -rf "$SCRIPT_DIR/AppleMusicClone.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/SurMusic"
if [ -f "$SCRIPT_DIR/Resources/AppIcon.icns" ]; then
    cp "$SCRIPT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi
if [ -d "$SCRIPT_DIR/Resources/AppIcons" ]; then
    rm -rf "$APP_DIR/Contents/Resources/AppIcons"
    cp -R "$SCRIPT_DIR/Resources/AppIcons" "$APP_DIR/Contents/Resources/AppIcons"
fi

cat > "$APP_DIR/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>SurMusic</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.SurMusic</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Sur Music</string>
    <key>CFBundleDisplayName</key>
    <string>Sur Music</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.3.0</string>
    <key>CFBundleVersion</key>
    <string>4</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.music</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Sur Music uses the microphone so you can search for songs and artists with your voice.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Sur Music uses speech recognition to transcribe voice searches into song and artist queries.</string>
</dict>
</plist>
PLIST

ENTITLEMENTS_FILE="$SCRIPT_DIR/.build/SurMusic.entitlements"
cat > "$ENTITLEMENTS_FILE" << 'ENT'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.device.audio-input</key>
    <true/>
</dict>
</plist>
ENT

codesign --force --deep --sign - --identifier com.local.SurMusic --entitlements "$ENTITLEMENTS_FILE" "$APP_DIR"

echo "Created and signed $APP_DIR"
