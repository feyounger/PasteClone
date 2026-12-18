#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/dist/PasteClone.app}"
VERSION="${2:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/Resources/Info.plist")}"
OUT="${3:-$ROOT/dist/PasteClone-$VERSION.pkg}"

if [ ! -d "$APP" ]; then
    echo "App bundle not found: $APP" >&2
    exit 1
fi
if ! command -v pkgbuild >/dev/null 2>&1 || ! command -v productbuild >/dev/null 2>&1; then
    echo "pkgbuild/productbuild not available (install Xcode Command Line Tools)." >&2
    exit 1
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/pasteclone-pkg.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "==> Building component package"
pkgbuild \
    --component "$APP" \
    --install-location "/Applications" \
    --identifier "com.local.PasteClone.pkg" \
    --version "$VERSION" \
    "$WORK/PasteClone-component.pkg" >/dev/null

echo "==> Adding Installer welcome / conclusion pages"
mkdir -p "$WORK/resources"
cp "$ROOT/Resources/pkg/welcome.html" "$WORK/resources/welcome.html"
cp "$ROOT/Resources/pkg/conclusion.html" "$WORK/resources/conclusion.html"
sed "s/@VERSION@/$VERSION/g" "$ROOT/Resources/pkg/Distribution.xml" > "$WORK/resources/Distribution.xml"

rm -rf "$OUT"
productbuild \
    --distribution "$WORK/resources/Distribution.xml" \
    --resources "$WORK/resources" \
    --package-path "$WORK" \
    "$OUT" >/dev/null

echo "==> Packaged PKG: $OUT"
