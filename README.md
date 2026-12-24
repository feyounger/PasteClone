# PasteClone

A native macOS clipboard manager prototype: inspired by Paste's bottom card rail and Quick Paste interaction, covering clipboard history, search, OCR, snippets, smart lists, Paste Stack, text transformations, and local backups.

> Current version **0.7.1** · macOS 14+ · Swift (AppKit + SwiftUI) · SQLite + FTS5 · no third-party dependencies · macOS only
>
> This project is an independent prototype, not affiliated with Paste or PasteNow, and does not include their source code or assets.

![Main panel](screenshots/redesign-main.png)

## Features

### Capture and content types
- Always-on menu bar app, invoked by a global hotkey (default `⌘⇧V`, customizable in Settings; "show/hide panel" also accepts a double-tap of one modifier key, e.g. `⌘` twice)
- Polls the system clipboard; supports text, rich text (RTF/HTML), links, images, files, and color values
- Records the source app and deduplicates identical content
- Ignores transient / concealed / auto-generated / remote clipboard markers
- Pauses capture while secure input is active and automatically skips common password managers
- Choose apps to exclude in Settings, with search and manual bundle ID editing

### Search and filtering
- SQLite FTS5 trigram full-text search; short queries fall back to LIKE automatically
- Type filter: All / Text / Link / Image / File / Snippet
- Filter by source app, time (Today / Last 7 days / Last 30 days), and "Pinned only"
- Save the current search and filters as a smart list
- Smart lists support source app, content type, text, date, and pinned conditions, with AND/OR

### Pasting experience
- A single click selects and a double-click pastes (default); the old "single click pastes" behaviour is still available in Settings
- Paste directly into the current app, or switch to "copy to clipboard only"
- Paste-style "Paste to…" target app picker (with a context menu)
- Multi-select paste: text joined with newlines, files/images written in a batch
- Quick Paste: `⌘1–9` / `⇧⌘1–9`
- **Paste Stack**: paste multiple items in order, with progress, next item, paste all remaining, move up/down, reverse, and clear

### Items, lists, and snippets
- Regular lists / smart lists; lists support color, icon, and manual sorting
- Reorder items within custom lists; drag a card onto a list chip
- Pin, delete, and open links/files/images
- `⌘E` edits body text or OCR text, `⌘R` renames, `⌘N` creates a new text item
- Snippets are independent of history cleanup and support `{date}`, `{time}`, `{datetime}`, and `{clipboard}` placeholders
- Local OCR: text in copied images is recognized automatically and added to search

### Text transformations / Quick Actions
- Right-click an item → "Quick Actions" to apply local transformations to text or image OCR
- Trim leading/trailing whitespace, collapse consecutive blank lines, sort lines, deduplicate lines, change case
- Format / minify JSON, strip tracking parameters from URLs, convert to Markdown links, Base64 encode/decode
- Preview the result and the character-count change first; choose "Copy result" or "Replace original item / snippet content / OCR text"

### UI and data
- Edge-to-edge bottom-docked shelf, pinboard tab strip, colour-coded card rail with size/character details, Quick Look large preview
- Multi-select (click / Shift / arrow keys / `⌘A`) and keyboard navigation
- Resizable window; Compact Mode can be enabled in Settings
- The Quick Look preview automatically truncates very long text (first 2,500 characters or first 45 lines by default) to avoid lag on large code blocks
- JSON backup import/export (text, snippets, lists, smart lists, memberships, and image data)
- History retention period, item limit, and cleanup
- Customizable main hotkey and paste stack hotkey; the main hotkey can be a single-modifier double-tap (needs Accessibility permission)

## Screenshots

| Settings | List manager |
| --- | --- |
| ![Settings](screenshots/redesign-settings.png) | ![List manager](screenshots/redesign-lists.png) |

![Snippet editor](screenshots/redesign-snippet.png)

![Compact mode](screenshots/redesign-compact.png)

## Quick start

### Run a build

From GitHub Releases, the recommended download is `PasteClone-0.7.1.dmg`: open the disk image, then drag **PasteClone** into the **Applications** folder.

You can also download the `.pkg` and double-click to install (it installs into Applications automatically), or download the `.zip`, extract it, and drag the app into Applications manually.

To use auto-paste for the first time, check PasteClone in **System Settings → Privacy & Security → Accessibility**. Without permission, clicking or pressing Return only copies to the clipboard and shows a hint. If macOS says "cannot verify the developer" on first launch, right-click the app and choose "Open".

### Build from source

Requires macOS 14+ and Xcode Command Line Tools:

```bash
xcode-select --install   # if not installed yet
cd PasteClone
./scripts/build.sh       # compile → self-test → build App / ZIP / DMG / PKG
open dist/PasteClone.app
```

Artifacts:

- `dist/PasteClone.app`
- `dist/PasteClone-<version>.zip`
- `dist/PasteClone-<version>.dmg` (drag to Applications)
- `dist/PasteClone-<version>.pkg` (installs to Applications automatically)

The version is read from `CFBundleShortVersionString` in `Resources/Info.plist`. See [docs/PACKAGING.md](docs/PACKAGING.md) for full packaging and release instructions.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Show/hide panel (global) | `⌘⇧V` (customizable) |
| Paste the next paste-stack item | `⌥⌘V` (customizable) |
| Paste the selected item directly | `↩`; or double-click a card to paste immediately |
| Paste the selected item as plain text | `⇧↩` |
| Copy the selected item only | `⌥↩` or `⌘C` |
| Quick Paste item 1–9 | `⌘1` … `⌘9` |
| Quick Paste as plain text | `⇧⌘1` … `⇧⌘9` |
| Switch between search field and results | `Tab` |
| Select / extend selection with arrow keys | `↑↓←→` / `Shift` + arrow keys |
| Multi-select | `⌘`-click toggles, `Shift`-click selects a range |
| Select all / select first and last | `⌘A` / `⌘↑` `⌘↓` |
| Switch to previous/next list | `⌘←` / `⌘→` |
| Quick Look large preview | `Space` |
| Pin / delete | `⌘P` / `⌘⌫` |
| Edit / rename / new text / open | `⌘E` / `⌘R` / `⌘N` / `⌘O` |
| Focus search / open Settings | `⌘F` / `⌘,` |
| Clear search or close panel | `Esc` |

When the search field is focused and a query is already present, the first `↩` only moves focus to the results area, and the second `↩` pastes; `⌥`-clicking a card selects it without pasting. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for details.

## Data and privacy

- Default data directory: `~/Library/Application Support/PasteClone/`
  - `PasteClone.sqlite` (SQLite, WAL mode)
  - `Images/` (image files)
- All data stays on this Mac; no network access or telemetry
- Use `--data-dir PATH` to specify an isolated data directory
- No app lock, database encryption, or iCloud sync yet

## Testing

```bash
# Run automatically by the build script
./scripts/build.sh

# Or run the headless self-test directly
dist/PasteClone.app/Contents/MacOS/PasteClone --self-test --data-dir /tmp/pasteclone-test
```

The self-test covers database migrations, FTS search, cleanup, lists, smart lists, filtering, editing, paste stack, and JSON backups. It uses a separate data directory and does not access the default clipboard history.

## Project structure

```text
PasteClone/
├─ Sources/
│  ├─ main.swift          CLI arguments, self-test, or app launch
│  ├─ App/                App lifecycle, settings, hotkeys, HUD, permissions
│  ├─ Capture/            Clipboard monitoring, capture, OCR, pasteboard write-back
│  ├─ Data/               Models, SQLite, FTS5, backups
│  ├─ UI/                 AppKit controllers and SwiftUI views
│  └─ Debug/              Demo data and headless self-test
├─ Resources/             Info.plist, AppIcon.icns
├─ scripts/               Build and icon generation scripts
├─ screenshots/           README screenshots
├─ docs/                  Architecture, development, packaging, and roadmap
├─ .github/workflows/     macOS build and tag release workflows
└─ dist/                  Local build artifacts (gitignored)
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the detailed layering and key flows.

## Platform support and packaging

| Platform | Status | Artifacts |
| --- | --- | --- |
| macOS 14+ | Supported | `PasteClone.app` / `.zip` |
| Windows | **Not supported yet** | None |
| iOS | Not supported yet | — |

The project is built entirely on macOS technologies: AppKit, Carbon hotkeys, Vision OCR, and NSWorkspace; **Windows cannot compile or package it directly**. If a Windows version is needed later, rewriting the UI shell with Tauri 2 and reusing the SQLite data model is recommended. See [docs/PACKAGING.md](docs/PACKAGING.md) for details, Mac signing/notarization notes, and GitHub Actions release instructions.

CI in this repository runs only on macOS runners; pushing a `v*` tag (whose version matches `Info.plist`) automatically builds the attachments and creates a GitHub Release.

## Documentation

- [Architecture and data model](docs/ARCHITECTURE.md)
- [Development, debugging, and contributing guide](docs/DEVELOPMENT.md)
- [Packaging and releases (macOS / Windows status)](docs/PACKAGING.md)
- [Roadmap](docs/ROADMAP.md)
- [Changelog](CHANGELOG.md)
- [Contributing guide](CONTRIBUTING.md)

## Known limitations

- Still a prototype: ad-hoc signing; no Developer ID signing, notarization, App Sandbox, or auto-updates
- Builds only for the current machine architecture (Apple Silicon or Intel); no universal binary yet
- No iCloud sync, iOS app, login/payments
- No app lock or at-rest encryption for the database/images
- File entries in backups store only paths; original files are not copied
- Paste Stack is kept for the current session and cleared on restart
- Drag-to-reorder items, rich-text editing, and image cropping are not implemented yet

## License and disclaimer

This project is open source under the [MIT License](LICENSE), Copyright © 2026 feyounger.

You may freely use, modify, distribute, and sublicense this project under the MIT License, including for commercial purposes; keep the copyright and license notices when redistributing.

Paste is a product of Paste Team ApS, and PasteNow is a product of Tutu Studio. This project is not affiliated with them; it is an independent technical prototype of a clipboard manager and contains no code or assets from those products.
