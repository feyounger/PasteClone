# Development, debugging, and contributing guide

## Environment

- macOS 14 or newer
- Xcode Command Line Tools (`xcode-select --install`); no full Xcode project needed
- Swift 5 language mode (currently using the Swift 6 compiler)
- System-provided SQLite, SQLite FTS5, and Vision

Current verified environment: macOS 26.6.2 arm64, Swift 6.3.3 command line tools. No third-party Swift packages are installed, and there is no Package.swift or Xcode project file; `scripts/build.sh` compiles all `.swift` files under `Sources/` directly with `swiftc`.

## Build and test

```bash
# Compile, build the app, ad-hoc sign, self-test, and package the zip
./scripts/build.sh

# Faster, unoptimized build
SWIFT_OPT=-Onone ./scripts/build.sh

# Run the headless self-test separately (uses a temporary data directory)
dist/PasteClone.app/Contents/MacOS/PasteClone --self-test --data-dir /tmp/pasteclone-test
```

Build artifacts are in `dist/` (gitignored):

- `dist/PasteClone.app`
- `dist/PasteClone-<CFBundleShortVersionString>.zip`

`build.sh` deletes old `PasteClone-*.zip` files in `dist/` and then generates a new one. Do not edit the app inside `dist/` by hand; it is overwritten on every build.

## Version number

`Resources/Info.plist` is the single source of truth for the version:

```xml
<key>CFBundleShortVersionString</key>
<string>0.7.1</string>
<key>CFBundleVersion</key>
<string>13</string>
```

- `CFBundleShortVersionString` is also used for `--version`, `--help`, and the zip file name.
- Update both fields before local packaging/release. Increment the last component for fixes, and the middle component for larger feature batches.
- GitHub tag releases require the tag to match the version, e.g. `v0.7.1`.

## Debug launch arguments

The following arguments are parsed in `Sources/main.swift` or handled by `AppDelegate` at launch. They are mainly used for headless self-tests, screenshots, and demos; they do not change normal launch behavior.

| Argument | Purpose |
| --- | --- |
| `--data-dir PATH` | Use an isolated data directory (strongly recommended for all testing) |
| `--self-test` | Run headless database/search/list/backup self-tests, then exit |
| `--demo-data` | Insert sample content (snippets, image OCR, files, colors, etc.) when the database is empty |
| `--show-panel` | Open the panel at launch |
| `--show-settings` | Open the settings window at launch |
| `--show-snippet-editor` | Open the new snippet window at launch |
| `--show-lists-manager` | Open the list manager window at launch |
| `--screenshot PATH` | Open the panel, write a window screenshot, then exit |
| `--screenshot-settings PATH` | Open settings and capture a screenshot, then exit |
| `--screenshot-snippet-editor PATH` | Snippet editor screenshot |
| `--screenshot-lists-manager PATH` | List manager screenshot |
| `--screenshot-delay SEC` | Seconds to wait before the screenshot (default about 2.5) |
| `--select-list NAME` | After opening the panel, select the list whose name matches |
| `--select-row N` | After opening the panel, select row N (debug/screenshots) |
| `--help` / `--version` | Print information and exit |

Example:

```bash
./dist/PasteClone.app/Contents/MacOS/PasteClone \
  --data-dir "$PWD/.build/demo" --demo-data --show-panel \
  --screenshot /tmp/pasteclone-panel.png --screenshot-delay 2.5
```

These arguments should only be used for local testing; a normal launch has no arguments. Demo/self-test data is never written to the default history.

## Data directory and reset

Default data:

```text
~/Library/Application Support/PasteClone/
├─ PasteClone.sqlite        # items / lists / lists_items / smart_lists / items_fts
├─ PasteClone.sqlite-wal
├─ PasteClone.sqlite-shm
└─ Images/                  # captured images
```

- Use `--data-dir /tmp/...` for testing, never the default database.
- The build script uses `.build/selftest-data` for the self-test, deleted and recreated on every build.
- If you delete the database by hand, quit PasteClone first, then delete the entire `PasteClone` directory; do not delete only `.sqlite` while keeping the WAL files.
- The default database upgrade to schema v3 was verified on a copy; migrations only add columns and keep user data.

## Accessibility permission and signing

- Testing paste/key sending requires Accessibility permission.
- An app launched through LaunchServices (e.g. `open -n -g -a dist/PasteClone.app --args ...`) gets TCC responsibility assigned to the app; when launched directly in a terminal by executable path, `AXIsProcessTrusted()` may return false, which does not mean the app itself lacks permission.
- The build script uses a stable ad-hoc designated requirement: `identifier "com.local.PasteClone"`. Rebuilding under the same Bundle ID usually reuses the existing Accessibility grant; if it still does not work, remove the old PasteClone entry in System Settings and add it again.
- Official distribution must switch to Developer ID signing and notarization; see [PACKAGING.md](PACKAGING.md).

## Code organization conventions

- Put new sources in the matching `Sources/App|Capture|Data|UI` directory; `build.sh` collects all `.swift` files automatically.
- UI/keyboard/paste orchestration lives in `ClipboardPanelController`; new windows and views should be split into their own files and interact with `AppDelegate` through closures/callbacks where possible.
- Public database methods must be accessed through the serial `Database.queue`; do not invoke another public method that performs `queue.sync` while already inside `queue.sync` (it will deadlock); use private `*Locked` methods for internal queries.
- When updating FTS, call `replaceFTS(id:text:)` and keep `search_text`/`content_hash` in sync.
- Settings keys use the `PasteClone.` prefix and are added to `AppSettings.Keys`; also add defaults and notify `.settingsDidChange`.
- New UI copy stays in Chinese; code comments briefly explain "why", not the obvious "what".
- Do not introduce third-party packages or network calls unless discussed separately.

## Adding a database field

1. Add the next version block in `Database.migrate()` based on the existing `PRAGMA user_version`; only add columns/tables, keeping old data.
2. Update the corresponding `select`, `insert`, `update` methods and model fields (with defaults for compatibility with old data).
3. Add migration results and behavior assertions to `SelfTest`.
4. Update the schema table in `docs/ARCHITECTURE.md`.
5. Run `./scripts/build.sh` (which runs the self-test).

## FAQ

### Pasting goes to an old target app

App switches must be observed via `didActivateApplicationNotification` on `NSWorkspace.shared.notificationCenter`, not `NotificationCenter.default`. This was fixed in 0.6.2: notifications on the wrong center never arrive, and `lastExternalApp` stays at the app that was frontmost at launch. Opening the panel now prefers the currently frontmost external app first, then falls back to `lastExternalApp`.

### Double-clicking never hits the same card twice

Do not scroll the card rail on mouse selection. The old issue was that clicking called `requestScroll()` to auto-center, causing the second click to land on another card; mouse selection now uses `setSelection(..., scroll: false)`, while keyboard selection still scrolls to the item.

### Hovering over large text stutters

`ItemPreviewView` only lays out the first 2,500 characters or first 45 lines of very long text and caches previews by item content signature; do not remove this limit, otherwise tens of thousands of characters can make one layout take nearly 1 second. If a full preview is really needed, open a separate editor window instead of rendering the full text on the hover path.

### When the settings/list windows are open

The settings window uses SwiftUI `Form` tabs; while the list manager window is open, external editing of items may be hidden by the panel. Test these windows with `--show-settings` or `--show-lists-manager` together with an isolated `--data-dir`.

## Pre-submit checklist

- [ ] `./scripts/build.sh` succeeds with `SELF TEST PASSED`
- [ ] Manually check the UI affected by this change (screenshots are welcome)
- [ ] Temporary data, `.build/`, `dist/`, `.DS_Store`, or user clipboard contents are not added to version control
- [ ] New features/fixes update the relevant docs (README, ARCHITECTURE, CHANGELOG, PACKAGING)
- [ ] If the Bundle ID or signing method is unchanged, confirm Accessibility permission still works; if changed, update the migration notes
- [ ] Do not commit generated `.zip` or `.app` files (produced by GitHub Release/CI)

## First push to GitHub

If there is no local git repository yet (as with this working copy):

```bash
cd PasteClone
git init -b main
git add .
git status                 # confirm dist/, .build/, .DS_Store are not staged
git commit -m "chore: prepare PasteClone 0.7.1 for GitHub"
git remote add origin git@github.com:<your-account>/<your-repo>.git
git push -u origin main
```

Before pushing, allow Actions to run in the GitHub repository under **Settings → Actions → General**; `.github/workflows/build.yml` builds and uploads the zip on push / PR, and `.github/workflows/release.yml` creates a Release when a `v*` tag is pushed. This project uses the MIT License; see `LICENSE` at the repository root.

## Related files

- [ARCHITECTURE.md](ARCHITECTURE.md) — modules, flows, data model
- [PACKAGING.md](PACKAGING.md) — local packaging, CI, signing/notarization, Windows status
- [ROADMAP.md](ROADMAP.md) — upcoming feature priorities
- [CHANGELOG.md](../CHANGELOG.md) — version changes
