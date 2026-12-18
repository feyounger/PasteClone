#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/.build"
DIST="$ROOT/dist"
APP="$DIST/PasteClone.app"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"
MODULE_CACHE="$BUILD/module-cache"
SWIFT_OPT="${SWIFT_OPT:--O}"
# Single source of truth for the app and archive version.
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist" 2>/dev/null || true)"
if [ -z "$VERSION" ]; then
    echo "Could not read CFBundleShortVersionString from Resources/Info.plist" >&2
    exit 1
fi

mkdir -p "$BUILD" "$DIST"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$MODULE_CACHE"

SOURCES=()
while IFS= read -r file; do
    SOURCES+=("$file")
done < <(find "$ROOT/Sources" -name '*.swift' -print | sort)

echo "==> Compiling ${#SOURCES[@]} Swift files for $ARCH"
swiftc \
    -swift-version 5 \
    $SWIFT_OPT \
    -target "${ARCH}-apple-macosx14.0" \
    -sdk "$SDK" \
    -module-cache-path "$MODULE_CACHE" \
    -o "$APP/Contents/MacOS/PasteClone" \
    "${SOURCES[@]}" \
    -framework AppKit \
    -framework SwiftUI \
    -framework Vision \
    -framework Carbon \
    -framework ServiceManagement \
    -framework ApplicationServices \
    -framework CoreGraphics \
    -framework ImageIO \
    -framework UniformTypeIdentifiers \
    -framework CryptoKit \
    -lsqlite3

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> Ad-hoc signing"
# Use a stable designated requirement instead of an ad-hoc CDHash-only
# requirement. macOS TCC (Accessibility) records the designated requirement
# when the user grants access; a CDHash is invalidated by every rebuild.
DESIGNATED_REQUIREMENT='=designated => identifier "com.local.PasteClone"'
codesign --force --deep --sign - --requirements "$DESIGNATED_REQUIREMENT" "$APP" >/dev/null 2>&1 || {
    echo "codesign failed" >&2
    exit 1
}

echo "==> Self test"
rm -rf "$BUILD/selftest-data"
"$APP/Contents/MacOS/PasteClone" --self-test --data-dir "$BUILD/selftest-data"

rm -f "$DIST"/PasteClone-*.zip "$DIST"/PasteClone-*.dmg "$DIST"/PasteClone-*.pkg
ditto -c -k --keepParent "$APP" "$DIST/PasteClone-$VERSION.zip"

echo "==> Built: $APP"
echo "==> Packaged: $DIST/PasteClone-$VERSION.zip"
if [ "${SKIP_INSTALLERS:-0}" != "1" ]; then
    "$ROOT/scripts/package-dmg.sh" "$APP" "$VERSION" "$DIST/PasteClone-$VERSION.dmg"
    "$ROOT/scripts/package-pkg.sh" "$APP" "$VERSION" "$DIST/PasteClone-$VERSION.pkg"
fi
