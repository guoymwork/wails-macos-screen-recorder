#!/bin/bash
set -e
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:$HOME/go/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=13.0

echo "==> Killing..."
pkill -f ScreenRecorder 2>/dev/null || true; sleep 1

echo "==> Cleaning..."
rm -rf build/bin/ScreenRecorder.app /Applications/ScreenRecorder.app

echo "==> Building..."
wails build 2>&1 | tail -3

echo "==> Applying icon..."
# 替换 app bundle 中的图标
ICON_SRC="icon.icns"
ICON_DST="build/bin/ScreenRecorder.app/Contents/Resources/icon.icns"
if [ -f "$ICON_SRC" ]; then
  cp "$ICON_SRC" "$ICON_DST"
  # 同时更新 Info.plist 中的图标引用
  PLIST="build/bin/ScreenRecorder.app/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile icon" "$PLIST" 2>/dev/null || \
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string icon" "$PLIST" 2>/dev/null || true
  echo "  Icon applied: $ICON_SRC -> $ICON_DST"
else
  echo "  Warning: $ICON_SRC not found, skipping icon replacement"
fi

echo "==> Signing..."
codesign --force --deep --sign - build/bin/ScreenRecorder.app

echo "==> Creating DMG..."
STAGING="/tmp/ScreenRecorder-dmg"
rm -rf "$STAGING" && mkdir -p "$STAGING"
cp -R build/bin/ScreenRecorder.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"
rm -f ScreenRecorder.dmg
hdiutil create -volname "ScreenRecorder" -srcfolder "$STAGING" -ov -format UDZO ScreenRecorder.dmg
rm -rf "$STAGING"

echo "==> Installing to /Applications..."
cp -R build/bin/ScreenRecorder.app /Applications/

echo "==> Opening..."
open /Applications/ScreenRecorder.app

echo ""
echo "Done. DMG: $(pwd)/ScreenRecorder.dmg ($(du -h ScreenRecorder.dmg | cut -f1))"
