# Changelog

This project roughly follows semantic `0.MAJOR.PATCH` versioning; each GitHub Release corresponds to a `v*` tag.

## 0.7.2

- The "show/hide panel" shortcut now also supports double-tapping a single modifier key, for example ⌘ twice
- Shortcut recording recognizes the double-tap (with a "press again" hint); it is displayed as "双击 ⌘" and stored in UserDefaults
- Double-tap detection is cancelled by regular typing, other modifiers, and slow taps; globally it requires Accessibility permission
- The shortcut recorder pauses registered shortcuts while capturing, so recording the current shortcut no longer fires it
- Visual refresh: a warm coral-accented frosted-glass shelf docked edge-to-edge along the bottom of the screen (iCopy-sized), left-aligned search + pinboard tab strip, optional compact filter strip, colour-coded cards with size/character details, and matching styling across settings, lists, editors and Paste Stack; the inspector is now Quick Look-only
- Motion polish: the shelf slides up from the bottom edge on show (and slides away on hide), cards use spring selection/hover with a lift-on-hover shadow, and Quick Look, the filter strip and HUD toasts fade smoothly
- Cards now cascade in with a subtle staggered rise when the shelf opens, and the slide curve was tightened for a snappier reveal
- The shelf now sits just above the Dock level, so it covers the Dock when summoned
- Cards now default to "single click selects, double-click pastes" (the single-click-paste mode remains in Settings)

## 0.7.1

- Added a DMG installer image: includes PasteClone.app, an Applications shortcut, a custom drag background, and INSTALL.txt; open it and drag the app to Applications
- Added a PKG installer: comes with welcome/conclusion pages and installs directly to /Applications
- `scripts/build.sh` now generates zip, dmg, and pkg in one run
- GitHub Actions builds and Release assets include all three formats

## 0.7.0

- Added text transformations / Quick Actions (right-click item → "Quick Actions")
- Supports trimming leading/trailing whitespace, collapsing consecutive blank lines, sorting lines, deduplicating lines, case conversion, JSON formatting/minifying, stripping tracking parameters from URLs, converting to Markdown links, and Base64 encoding/decoding
- Shows a preview and character-count change before applying; copy the result to the clipboard or replace the original item / snippet content / image OCR text
- Text transformations work on image OCR text; added pure-function self-test coverage

## 0.6.3

- Fixed oversized or very tall images overflowing clipboard cards: thumbnails use fixed width and height with strict clipping
- Added clipping protection for images in the right-hand preview

## 0.6.2

- Fixed the paste target being stuck on the app that was frontmost at launch (WeChat at the time): app activation notifications were previously observed on `NotificationCenter.default`, now on `NSWorkspace.shared.notificationCenter`
- When opening the panel, prefer the currently frontmost external app, and track recent external apps in real time
- Remove observers from the correct notification center on quit

## 0.6.1

- Fixed lag when previewing long text: previews show at most the first 2,500 characters or first 45 lines and display a truncation hint; copy/edit still use the full text
- Cache previews by item content signature so repeated hovering over the same item no longer rebuilds the view
- Preview layout/drawing for a 38,596-character item dropped from about 2.1 s to about 80 ms (benchmark)

## 0.6.0

- Added paste behavior settings: paste directly / copy only, wait on single click / double-click only to paste, and secure input protection
- Added Paste Stack: add, next item (`⌥⌘V`), all remaining, reorder, reverse, and clear
- Added item editing, renaming, new text, and open (`⌘E` / `⌘R` / `⌘N` / `⌘O`)
- Added source app / time / pinned-only filters, which can be saved as smart lists
- Smart lists support pinned conditions, "Today", and the snippet type
- List color/icon/sorting, moving items up/down within a list, and dragging cards onto list chips
- Visual excluded-app picker
- Resizable window, Compact Mode, customizable main hotkey and paste stack hotkey
- JSON backup import/export
- Fixed the issue where a card auto-centered after clicking, causing a double-click to land on another card

## 0.5.1

- Fixed double-click paste (mouse selection no longer auto-centers/scrolls; a second click on the same card pastes immediately)
- Single click waits for the double-click interval before pasting, with protection to cancel a pending paste

## 0.5.0

- Panel hint and "Enable auto-paste…" button when Accessibility permission is missing
- Panel state updates and hints are triggered after permission is granted without restarting

## 0.4.0

- Use a stable ad-hoc designated requirement based on Bundle ID, so Accessibility permission is reused where possible after rebuilding
- Removed the old fixed target app; use the current frontmost app / cooperative activation

## 0.1–0.3

- Initial prototype: clipboard capture, FTS5 search, OCR, pinning, snippets, regular/smart lists, context menus, and the bottom card rail
