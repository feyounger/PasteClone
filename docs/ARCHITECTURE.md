# Architecture and data model

## Overview

PasteClone is a native macOS menu bar app with no network access. The UI is a hybrid of AppKit window/keyboard routing and SwiftUI content views; the data layer uses the system-provided `libsqlite3` (with FTS5).

```text
Global hotkey ─▶ AppDelegate (settings, windows, activation, menus)
                      │
                      ▼
       ClipboardPanelController (lists, filters, selection, paste, editing)
             │                              │
             ▼                              ▼
   SwiftUI Views                    Database (SQLite/FTS5)
   Rail · Preview                   items · lists · backup
   Settings · Stack                       ▲
                                          │
Clipboard ─▶ ClipboardMonitor             │
                 ├─▶ ClipboardCapture ────┤
                 └─▶ OCRService ──────────┤
                                          │
Paste ─────▶ PasteboardWriter ────────────┘
```

- Entry point: `Sources/main.swift` parses command-line arguments; on normal launch it creates `AppDelegate` and runs `NSApplication`.
- Runs with the `.accessory` activation policy (`LSUIElement`), has no Dock icon, and stays in the menu bar.
- No third-party packages, and no network, telemetry, or cloud services.

## Directory and responsibilities

| Path | Responsibility |
| --- | --- |
| `Sources/main.swift` | Version info, `--data-dir`, `--self-test`, and screenshot/debug options |
| `Sources/App/AppDelegate.swift` | Lifecycle, menu bar, panel display, external app tracking, editor/settings window entry points |
| `Sources/App/AppSettings.swift` | UserDefaults settings and notifications: paste mode, single-click behavior, excluded apps, hotkeys, compact mode, etc. |
| `Sources/App/HotKeyManager.swift` | Carbon `RegisterEventHotKey` for key-combination shortcuts (main panel and paste-stack next item) |
| `Sources/App/DoubleTapModifierDetector.swift` | Pure state machine that recognizes a double-tap of one modifier key |
| `Sources/App/DoubleTapShortcutMonitor.swift` | Global/local `flagsChanged` monitor for the main panel's modifier double-tap shortcut (needs Accessibility permission) |
| `Sources/App/KeyCombo.swift` | Shortcut model (key combination or modifier double-tap), Carbon modifier conversion, display text |
| `Sources/App/PasteStackManager.swift` | In-session paste stack state (item IDs, progress, ordering, advance) |
| `Sources/App/Permissions.swift` | Accessibility permission check, hints, and the System Settings entry |
| `Sources/App/LoginItemManager.swift` | `SMAppService` login item |
| `Sources/Capture/ClipboardMonitor.swift` | Polls `NSPasteboard.changeCount` every 0.35 s; content filtering and type dispatch |
| `Sources/Capture/ClipboardCapture.swift` | Builds `ClipboardItem`, writes image files, deduplicates by content hash, writes to the database |
| `Sources/Capture/OCRService.swift` | Local Vision OCR; updates the database after recognition completes on a background queue |
| `Sources/Capture/PasteboardWriter.swift` | Writes single/multiple items back to `NSPasteboard`; snippet placeholder expansion |
| `Sources/Data/Database.swift` | SQLite connection, migrations (user_version 1→3), queries, lists, FTS, cleanup, backup restore |
| `Sources/Data/ClipboardItem.swift` | Item model and display helper properties |
| `Sources/Data/TextTransformation.swift` | Local text transformations (whitespace/line handling/JSON/URL/Base64) |
| `Sources/Data/ListModels.swift` | Regular lists, smart lists, rules, filters, and appearance models |
| `Sources/Data/BackupService.swift` | JSON backup export/import, embedded image data, list name conflict handling |
| `Sources/UI/ClipboardPanelController.swift` | Main panel controller (~2100 lines): filters, selection, keyboard, paste, stack, lists, drag and drop |
| `Sources/UI/ClipboardRailView.swift` | Horizontal card rail, hover, context menu, drag provider |
| `Sources/UI/ItemPreviewView.swift` | Right-hand preview; long-text truncation, image/OCR/file/color content |
| `Sources/UI/SettingsView.swift` | Settings window tabs: General / Paste / Shortcuts / Excluded Apps / Data |
| `Sources/UI/AppExclusionPickerView.swift` | Searchable, checkable picker for excluding running apps |
| `Sources/UI/ListsManagerView.swift` | Regular/smart list management, colors/icons, rule editing |
| `Sources/UI/PasteStackView.swift` | Paste stack window |
| `Sources/UI/TextItemEditorView.swift` | Plain text / image OCR editing window |
| `Sources/UI/SnippetEditor{View,Controller}.swift` | Snippet editor |
| `Sources/UI/ShortcutRecorderView.swift` | Shortcut recorder control |
| `Sources/UI/ListDropChipView.swift` | List chips shown while dragging cards (custom drag-and-drop type) |
| `Sources/App/HUDController.swift` | Lightweight HUD hints |
| `Sources/Debug/DemoData.swift` | `--demo-data` sample content |
| `Sources/Debug/SelfTest.swift` | `--self-test` headless tests |

`ClipboardPanelController.swift` is the largest file at the moment: new features should preferably be added as independent models/views/window controllers; only main-panel selection and paste orchestration belong there.

## Main flows

### 1. Clipboard capture

1. `ClipboardMonitor` checks `changeCount` every 0.35 s using a main RunLoop Timer.
2. Skips: monitoring paused, own app, excluded apps (including password managers under secure input protection), system secure input state, `org.nspasteboard.TransientType` / `ConcealedType` / `AutoGeneratedType`, and iOS remote clipboard markers.
3. Read order: file URLs → images → text/rich text (retaining both RTF and HTML).
4. `ClipboardCapture` computes a content hash; when it matches an existing item, it updates last-used time and source app; otherwise it inserts a new item.
5. Images are written to `Images/`, then `OCRService` recognizes them with Vision on a dedicated background queue (`zh-Hans`, `en-US`); results are written via `Database.updateOCR` and update FTS.
6. Before writing the pasteboard itself, the app calls `markCurrentChangeCount()` to avoid self-capture.

### 2. Search and filtering

- `Database.fetchItems` accepts a type `filter`, search terms, list scope `scope`, source app, date filter, and pinned-only option.
- Query terms are split on whitespace; 3 or more Unicode scalars use FTS5 trigram (`MATCH`, with terms double-quoted and escaped), shorter ones fall back to `LIKE`.
- Source/date/pinned and list scope are all assembled into parameterized SQL fragments; user input is never concatenated.
- Default order: pinned first → most recently used descending; **regular list scope** is ordered manually by `list_items.position`.
- Smart lists decode `rules_json` into a rule array and convert it into SQL clauses, supporting AND (all) or OR (any).

### 3. Panel and pasting

- `AppDelegate.showPanel` picks the paste target: prefers the currently frontmost external app; if PasteClone itself or the settings window is frontmost, it falls back to `lastExternalApp`.
- External app switches are tracked via `didActivateApplicationNotification` on `NSWorkspace.shared.notificationCenter`. **Note: not `NotificationCenter.default`** — this was fixed in 0.6.2.
- `ClipboardPanelController.show` resets search and temporary filters, rebuilds the list/source menus, then forces activation of the panel and focuses the search field.
- A mouse click selects the card; if the click is a "single-click paste", it waits `NSEvent.doubleClickInterval` before calling `performPaste`; a second click on the same card within the interval pastes immediately and cancels the timer. Right-click, clicking outside the rail, dragging, or hiding the panel cancels the wait.
- `performPaste`:
  1. Writes to the pasteboard (`PasteboardWriter`) and updates the item's `last_used_at`.
  2. In "copy only" mode and not an explicit "Paste to", only hides the panel and shows a hint, without activating the target.
  3. Determines the target app (explicit target > current frontmost external app > target recorded when opening the panel).
  4. Hides the panel, activates the target via cooperative activation / `activate(from:)`, polls until it becomes frontmost, then waits 150 ms for the key window to settle.
  5. Sends `⌘V` via `CGEvent`; without Accessibility permission it only shows a hint and keeps the copied content.
- `PasteboardWriter` prefers RTF/HTML/images/files; plain-text paste writes only strings. Multi-select text is joined with newlines; multiple files/images are written in a batch.

### 4. Paste Stack

- `PasteStackManager.shared` lives only in the current process: `itemIDs` and `nextIndex`.
- Adding: card context menu "Add to Paste Stack", or the panel's "Paste Stack" menu adds the current selection.
- The global `⌥⌘V` (customizable in Settings) calls `pasteNextStackItem`; on success it calls `advance()`; after the last item it shows completion progress.
- The Paste Stack window can reorder remaining items, reverse, remove, paste the next or all remaining items, and clear. The list re-reads items from the database on demand; deleted items are skipped automatically when advancing.
- Paste stack contents are not preserved across restarts (intentionally kept simple).

### 5. Lists and editing

- Custom lists use a `lists` + `list_items` many-to-many relation; deleting a list does not delete items; deleting an item cascades its memberships via foreign keys.
- `list_items.position` is used for manual ordering; `addItemToList` uses the current max position + 1, and `moveItemInList` reorders and rewrites positions.
- A smart list's `rules_json` can be written by hand; `SmartListRule`/`SmartListField` provide the UI and execution.
- Editing a text item: `updateTextItem` updates the body, title, search text, and hash and rebuilds FTS, while clearing RTF/HTML (so old formatting does not override new plain text); images only edit OCR text.
- `⌘R` rename updates `title` and the search index; `⌘N` creates a new plain-text item without writing to the system pasteboard.
- `⌘O` opens links/files/images with `NSWorkspace.open`.

### 6. Backup

`BackupService` writes versioned JSON (current format `version: 1`):

- `items`: full `ClipboardItem` (including RTF/HTML, OCR, source, etc.)
- `lists` / `smartLists`: list structure, rules, colors/icons/sorting
- `memberships`: `listID → [itemID order]`
- `imageData`: `itemID → PNG/original image data`

Import merges: items/lists with the same ID are not created twice, and existing items remain unchanged. Conflicting list names are automatically renamed (e.g. `Last 7 days 2`). Import never deletes existing data. File-type items store only paths and do not embed the original files.

## Data storage

Default directory `~/Library/Application Support/PasteClone/`:

- `PasteClone.sqlite` (WAL, `synchronous=NORMAL`, foreign keys on)
- `Images/` (image files; the database stores only paths)

Schema migrations are managed via `PRAGMA user_version`:

| Version | Content |
| --- | --- |
| 1 | `items`, `items_fts` (FTS5 trigram) |
| 2 | `lists`, `list_items`, `smart_lists`; default smart list seeds |
| 3 | list `color_hex`/`icon`/`sort_order`, list item `position` |

Main tables:

- `items`: `type` (text/link/image/file), `plain_text`, `search_text`, `rtf_data`, `html_data`, `image_path`, `file_paths`, `ocr_text`, `color_hex`, `is_pinned`, `is_snippet`, `content_hash`, `byte_size`, source and time fields
- `items_fts`: `id UNINDEXED`, `search_text`, trigram tokenizer; all inserts/updates/deletes are kept in sync by database methods
- `lists`: custom lists (color, icon, sort)
- `list_items`: composite primary key `(list_id, item_id)`, `added_at`, `position`
- `smart_lists`: `match_all`, `rules_json`, color, icon, sort

Settings are stored in `UserDefaults` with keys prefixed `PasteClone.` (monitoring, retention period, count, excluded list, paste mode, single-click behavior, compact mode, hotkeys, secure input protection, etc.).

## Concurrency and threading

- `Database` uses one serial `DispatchQueue`; public methods mostly run inside `queue.sync` to avoid concurrent access to the SQLite connection.
- UI, HotKey/Workspace notifications, and the clipboard timer all run on the main thread / RunLoop.main.
- OCR runs asynchronously on a dedicated utility queue; when done, it writes via the main-thread database queue and posts change notifications.
- `AppSettings` is an `ObservableObject`; property writes go to `UserDefaults` and broadcast `.settingsDidChange`.
- View models observe `.itemsDidChange`, `.listsDidChange`, `.settingsDidChange`, `.pasteStackDidChange` via NotificationCenter.

## Design trade-offs

- **Zero third-party dependencies**: uses the SQLite C API and system frameworks directly, reducing install size and supply-chain risk; the cost is more SQL/statement boilerplate.
- **Hybrid UI**: SwiftUI draws the card rail, preview, settings, and editors; AppKit handles `NSPanel`, keyboard focus, native search field, drop targets, and menus, making it easier to cover macOS-specific focus and paste behavior.
- **ad-hoc signing + stable designated requirement**: keeps local rebuilds from invalidating Accessibility permission where possible; this is not a secure distribution approach — official distribution must use Developer ID, Hardened Runtime, and notarization.
- **Local-first**: no network, no telemetry; no database/image encryption or app lock yet.
- **Preview protection**: very long text only lays out the first 2,500 characters or first 45 lines, and previews are cached by item content signature to avoid second-scale relayout on hover; copy/edit still use the full text.
- **Conservative migrations**: migrations only add columns, never delete or modify user data, and set `user_version` at each step.

## Extension points

Preferred places for new features:

- Pre-copy content transformation: `Sources/Capture/PasteboardWriter.swift` and context-menu commands
- New filter conditions: `SmartListField`/`SmartListRule`, `Database.ruleClause`, `Database.fetchItems`
- New list capabilities: list migrations and `ListsManagerView`, the scope branch of `fetchItems`
- New data types: `ClipboardItem` + `ClipboardCapture` + `ClipboardRailView`/`ItemPreviewView` + writer logic
- Global hotkeys: `KeyCombo` (display and recording) → `HotKeyManager` (key-combination registration) or `DoubleTapShortcutMonitor` (single-modifier double-tap) → `AppDelegate` (actions)

Any new schema change requires updating `Database.migrate()` and `SelfTest` together.
