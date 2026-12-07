#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_PATH="$SCRIPT_DIR/Sur Music.app"
DMG_NAME="Sur-Music-macOS.dmg"
OUT_DMG="/tmp/$DMG_NAME"
RW_DMG="/tmp/Sur-Music-rw.dmg"
STAGE_DIR="/tmp/sur-music-dmg-stage"
VOL_NAME="Sur Music"

if [[ ! -d "$APP_PATH" ]]; then
    echo "Sur Music.app not found at $APP_PATH. Run ./build_app.sh first."
    exit 1
fi

rm -rf "$STAGE_DIR" "$RW_DMG" "$OUT_DMG"
mkdir -p "$STAGE_DIR"

cp -R "$APP_PATH" "$STAGE_DIR/Sur Music.app"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
    -srcfolder "$STAGE_DIR" \
    -volname "$VOL_NAME" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size 40m \
    "$RW_DMG" >/dev/null

MOUNT_DIR="/Volumes/$VOL_NAME"
if [[ -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -quiet || true
fi

hdiutil attach "$RW_DMG" -mountpoint "$MOUNT_DIR" -readwrite -noverify -noautoopen >/dev/null

# Configure Finder drag-to-install layout
osascript <<EOF || true
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {220, 160, 800, 500}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 104
        set position of item "Sur Music.app" of container window to {165, 165}
        set position of item "Applications" of container window to {415, 165}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF

sync
hdiutil detach "$MOUNT_DIR" -quiet
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT_DMG" >/dev/null

rm -rf "$STAGE_DIR" "$RW_DMG"
echo "Created drag-to-install DMG: $OUT_DMG"
ls -lh "$OUT_DMG"
