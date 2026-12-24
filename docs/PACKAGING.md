# Packaging and releases

## Platform support matrix

| Platform | Status | Artifacts | Notes |
| --- | --- | --- | --- |
| macOS 14+ | ✅ Supported | `PasteClone.app`, `.zip`, `.dmg`, `.pkg` | The only buildable platform right now |
| Windows | ❌ Not supported yet | — | Current code is a native AppKit/Carbon/Vision implementation and cannot be compiled directly |
| iOS | ❌ Not supported yet | — | No iOS target |

**Important: this repository currently has no Windows source, Windows build script, or Windows CI.** Do not treat the macOS `.app` or `.zip` as a Windows package. Windows suggestions appear below, but they are not available features yet.

---

## Local macOS packaging

### Prerequisites

- macOS 14+
- Xcode Command Line Tools:
  ```bash
  xcode-select --install
  ```
- `swiftc`, `codesign`, `ditto`, `/usr/libexec/PlistBuddy`, `hdiutil`, `pkgbuild`, `productbuild` (all system tools)
- Optional: `osascript` and `SetFile` for writing the Finder icon layout / volume icon on the DMG; skipped automatically without a GUI, and a usable DMG is still generated

No Xcode project or extra package manager is required. `scripts/build.sh` compiles all `.swift` files under `Sources/` directly.

### One-command build

```bash
cd PasteClone
./scripts/build.sh
```

Available environment variables:

```bash
SWIFT_OPT=-Onone ./scripts/build.sh   # faster debug build
SKIP_INSTALLERS=1 ./scripts/build.sh   # build app + zip only, skip DMG/PKG
```

Script steps:

1. Read `CFBundleShortVersionString` from `Resources/Info.plist` as the version (single source of truth).
2. Compile all Swift files with `swiftc -swift-version 5 -target $(uname -m)-apple-macosx14.0`.
3. Assemble `dist/PasteClone.app`, writing `Info.plist`, `PkgInfo`, and `AppIcon.icns`.
4. Sign with a stable ad-hoc designated requirement:
   `=designated => identifier "com.local.PasteClone"`.
5. Run the headless self-test (isolated data directory `.build/selftest-data`).
6. Remove old zip/dmg/pkg files and create the zip with `ditto -c -k --keepParent`.
7. Call `scripts/package-dmg.sh`: create a UDRW image with an Applications shortcut, write the custom background and Finder layout, then compress it into a read-only UDZO DMG.
8. Call `scripts/package-pkg.sh`: install the app to `/Applications` with `pkgbuild --component`, then add welcome/conclusion pages with `productbuild`.

Artifacts:

- `dist/PasteClone.app`
- `dist/PasteClone-<version>.zip`
- `dist/PasteClone-<version>.dmg`
- `dist/PasteClone-<version>.pkg`

### DMG installer image

`dist/PasteClone-<version>.dmg` uses the standard drag-to-install experience:

- The volume contains `PasteClone.app`, an `Applications` shortcut pointing to `/Applications`, and `INSTALL.txt`
- The background `Resources/dmg-background.png` has a "Drag to Applications" arrow
- If Finder scripting is available, a `.DS_Store` is written to set icon positions/background; otherwise the script prints a warning and continues with a plain layout, without failing CI
- Can be rebuilt separately: `./scripts/package-dmg.sh dist/PasteClone.app <version> dist/PasteClone-<version>.dmg`

### PKG installer

`dist/PasteClone-<version>.pkg` is designed for a "double-click and follow the Installer prompts" automatic installation:

- Component package uses `pkgbuild --component ... --install-location /Applications`
- Product package uses `productbuild`, with `Resources/pkg/welcome.html` and `conclusion.html`
- Verify: `pkgutil --payload-files dist/PasteClone-<version>.pkg | head`
- Can be rebuilt separately: `./scripts/package-pkg.sh dist/PasteClone.app <version> dist/PasteClone-<version>.pkg`
- Currently an unsigned installer package (the app is ad-hoc signed); on a new Mac, Gatekeeper may still block the first launch — right-click → Open, or allow it in System Settings → Privacy & Security

### Architecture

- On Apple Silicon, compiles to `arm64` (minimum deployment target macOS 14).
- On Intel, compiles to `x86_64`.
- **The current script does not produce a universal binary**, and there is no CI architecture matrix. To ship an Intel build from Apple Silicon, build on an Intel runner (or later compile `arm64`/`x86_64` separately, merge with `lipo -create`, then sign).
- On GitHub Actions, the artifact architecture depends on the runner's OS image; after downloading, check with `file`/`lipo -info dist/PasteClone.app/Contents/MacOS/PasteClone`.

## Distribution, signing, and Accessibility

Currently **ad-hoc signed**, suitable only for local development and prototype verification:

- When another Mac downloads the zip from the network, Gatekeeper may report "unidentified developer". Local testing can right-click → Open, or temporarily remove the quarantine attribute (`xattr -dr com.apple.quarantine ...`); this is not a long-term public distribution approach.
- To keep the permission working after local rebuilds, the script pins a Bundle ID–bound designated requirement. If you change the Bundle ID, signing identity, or bundle path, Accessibility permission will most likely need to be granted again.
- If permission misbehaves: remove PasteClone in **System Settings → Privacy & Security → Accessibility** and add it again; or run `tccutil reset Accessibility com.local.PasteClone` in Terminal and grant permission again.

Proper public macOS distribution requires:

1. A Developer ID Application certificate from the Apple Developer Program.
2. Sign with `codesign --options runtime --timestamp` and Hardened Runtime; if App Sandbox is enabled later, handle permissions/entitlements separately.
3. Submit for notarization with `xcrun notarytool submit PasteClone.zip --wait`, then staple the ticket to the app with `xcrun stapler staple`; DMGs can be signed with Developer ID Application, PKGs need a Developer ID Installer certificate, and then notarize the respective artifacts.
4. Wire the above steps into release workflow secrets (do not commit certificates or passwords).
5. Then consider Sparkle auto-updates, version release notes, and crash reporting.

The repository currently has no such secrets or official signing scripts; `build.sh` only does ad-hoc signing.

## GitHub Actions

The repository ships with two workflows:

### `.github/workflows/build.yml`

- Trigger: push to `main`, pull request, manual `workflow_dispatch`
- Runs on: `macos-latest`, executing `./scripts/build.sh`
- Uploads artifacts: `PasteClone-<commit>.zip`, `.dmg`, `.pkg` (Actions artifacts, not official Releases)
- No Developer ID signing/notarization

### `.github/workflows/release.yml`

- Trigger: push a `v*` tag
- First checks that the tag matches `CFBundleShortVersionString` in `Info.plist` (e.g. tag `v0.6.2` corresponds to `0.6.2`)
- Builds, self-tests, then publishes zip / dmg / pkg with `gh release create` and generates release notes
- Requires the workflow's `contents: write` permission (already declared in the file)
- Requires allowing Actions to create releases in repository Settings → Actions → General (usually allowed by default); if organization policy disables `GITHUB_TOKEN` writes, use manual releases or configure a fine-grained PAT

### Releasing a new version

1. Update `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`.
2. Update `CHANGELOG.md`, and README/screenshots if needed.
3. Run `./scripts/build.sh` locally and confirm `SELF TEST PASSED`.
4. Commit and push, then tag:
   ```bash
   git tag v0.7.1
   git push origin v0.7.1
   ```
5. Wait for Actions to finish, then download `PasteClone-0.7.1.dmg` / `.pkg` / `.zip` from GitHub Releases. Release notes should clearly state "macOS 14+ only".

### Manual release (without Actions)

```bash
./scripts/build.sh
gh release create v0.7.1 dist/PasteClone-0.7.1.zip dist/PasteClone-0.7.1.dmg dist/PasteClone-0.7.1.pkg --title "PasteClone v0.7.1" --generate-notes
```

Or create a Release on the GitHub website and drag in the zip / dmg / pkg. **Do not commit `dist/` to git** (already in `.gitignore`).

---

## Windows status and future plan

### Why there is no Windows build yet

This project is a native macOS implementation in Swift + system frameworks, heavily relying on:

- AppKit / SwiftUI macOS windows and menus
- Carbon `RegisterEventHotKey` global hotkeys
- `NSPasteboard` clipboard APIs
- Vision image OCR
- `NSWorkspace` frontmost app tracking
- `CGEvent` sending `⌘V`, `SMAppService` login item
- `codesign` / TCC Accessibility permission path

Swift itself runs on Windows, but most of the above frameworks/APIs have no Windows equivalents; the repository also has no Windows UI or Windows self-tests. **Running `swift build` on Windows or copying `build.sh` will not produce a usable app.**

### If a Windows version is built later

Recommended order:

| Option | Fit | Notes |
| --- | --- | --- |
| **Tauri 2 + Rust core** | Recommended | Web frontend for UI, system capabilities in Rust; good cross-platform installer support; SQLite data model can be reused |
| Electron + better-sqlite3 | Viable | Fast UI development, but larger install size and memory usage |
| Avalonia / .NET | Viable | Good native-control experience, but requires a complete C# rewrite |
| Swift on Windows | Not recommended | UI, hotkeys, OCR, and paste injection all need rewriting; Swift's Windows ecosystem and packaging toolchain are still immature |

Platform capabilities the Tauri 2 route needs:

- Clipboard monitoring: Windows clipboard API / `WM_CLIPBOARDUPDATE`; macOS keeps using `NSPasteboard`
- Global hotkeys: Tauri global-shortcut plugin; macOS can keep the Carbon implementation or use the plugin uniformly
- Active window and target app: Win32 `GetForegroundWindow`/process info; macOS uses `NSWorkspace`
- Auto-paste: Windows `SendInput` sending Ctrl+V; macOS keeps `CGEvent` / Accessibility
- OCR: Windows.Media.Ocr or Tesseract; macOS uses Vision
- Login item, permissions, tray menu: per-platform implementations
- The database schema and backup JSON can be shared, but must be implemented in Rust or a frontend-side SQLite layer

No scaffolding exists yet; **before a real Windows implementation exists, do not add a fake `build-windows.ps1` or Windows workflow to the repository**. If the Tauri route is taken, the usual commands would be:

```bash
npm ci
npm run tauri build
# Windows artifacts: src-tauri/target/release/bundle/msi/*.msi (or NSIS *.exe)
# macOS artifacts: src-tauri/target/release/bundle/dmg/*.dmg
```

Public Windows distribution also requires an Authenticode code-signing certificate (EV or standard), plus separate `windows-latest` / `macos-latest` build jobs. The current workflows only cover macOS.

---

## Pre-release checklist

- [ ] `Resources/Info.plist` version, CHANGELOG, and git tag all match
- [ ] Build, self-test, and app launch checks pass
- [ ] Release notes state the supported platform (currently macOS 14+ only) and architecture (arm64 or x86_64)
- [ ] Do not commit `.build/`, `dist/`, `.DS_Store`, user data, or certificates to the repository
- [ ] Replace ad-hoc signing with Developer ID + Hardened Runtime + notarization before public distribution
- [ ] Before claiming Windows support, have a working Windows build and self-test; otherwise clearly state "macOS only" in the README/Release
