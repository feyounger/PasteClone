#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/dist/PasteClone.app}"
VERSION="${2:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")}"
OUT="${3:-$ROOT/dist/PasteClone-$VERSION.dmg}"

if [ ! -d "$APP" ]; then
    echo "App bundle not found: $APP" >&2
    exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pasteclone-dmg.XXXXXX")"
MOUNT="/Volumes/PasteClone"
MOUNTED=0
cleanup() {
    if [ "$MOUNTED" = "1" ]; then
        hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/PasteClone.app"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/Resources/dmg-background.png" "$STAGE/.background/background.png"
cp "$ROOT/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"
cat > "$STAGE/INSTALL.txt" <<TEXT
PasteClone $VERSION
=================

1. 将 PasteClone.app 拖到 Applications（应用程序）文件夹。
2. 从“应用程序”中打开 PasteClone。
3. 首次打开如提示“未验证的开发者”，请右键点击应用并选择“打开”。
4. 在“系统设置 → 隐私与安全性 → 辅助功能”中允许 PasteClone。

系统要求：macOS 14 或更新版本。
当前构建为 ad-hoc 签名，尚未经过 Apple 公证。
TEXT

echo "==> Creating writable DMG staging image"
hdiutil create -volname "PasteClone" -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$WORK/PasteClone-rw.dmg" >/dev/null
hdiutil attach -readwrite -noverify -noautoopen "$WORK/PasteClone-rw.dmg" >/dev/null
MOUNTED=1
/usr/bin/SetFile -a C "$MOUNT" >/dev/null 2>&1 || true

# The background and icon positions live in Finder metadata (.DS_Store).
# Do this only when a Finder session can be scripted; headless CI still
# gets a functional drag-install DMG with the Applications symlink.
if [ "${PASTECLONE_DMG_LAYOUT:-1}" != "0" ] && command -v osascript >/dev/null 2>&1; then
    echo "==> Applying Finder layout"
    if ! osascript 2>"$WORK/layout-error.log" <<'APPLESCRIPT'
with timeout of 20 seconds
    tell application "Finder"
        tell disk "PasteClone"
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set the bounds of container window to {400, 100, 1060, 500}
            set viewOptions to the icon view options of container window
            set arrangement of viewOptions to not arranged
            set icon size of viewOptions to 96
            set background picture of viewOptions to file ".background:background.png"
            set position of item "PasteClone.app" of container window to {165, 200}
            set position of item "Applications" of container window to {495, 200}
            set position of item "INSTALL.txt" of container window to {330, 330}
            close
            open
            update without registering applications
            delay 1
        end tell
    end tell
end timeout
APPLESCRIPT
    then
        echo "==> Warning: Finder layout skipped (automation unavailable); continuing with plain DMG layout" >&2
        sed 's/^/    /' "$WORK/layout-error.log" >&2 || true
    fi
fi

sync
hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || hdiutil detach "$MOUNT" -force -quiet >/dev/null 2>&1 || true
MOUNTED=0
rm -rf "$OUT"
hdiutil convert "$WORK/PasteClone-rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
echo "==> Packaged DMG: $OUT"
