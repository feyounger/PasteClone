# Roadmap

This document lists planned feature directions, roughly ordered by value / implementation cost. The current version is 0.7.1, still a local prototype.

## Next (recommended priority)

- [x] Text cleanup and transformations: whitespace, line handling, JSON, stripping URL tracking parameters, Markdown links, Base64 encoding/decoding (0.7.0)
- [ ] Smart content detection: verification codes, emails, phone numbers, URLs, JSON, etc.; short-lived verification codes
- [ ] Search syntax: `app:`, `type:`, `before:`/`after:`, and highlighting search matches
- [ ] Automatic local backups: scheduled exports, keeping the most recent N backups
- [ ] Tags: multiple tags per item, and tag filtering in smart lists
- [ ] Custom quick actions, URL Scheme, Shortcuts / Raycast / CLI interfaces
- [ ] Drag-to-reorder items (custom lists currently use context-menu move up/down)

## Content and interaction enhancements

- [ ] Rich-text preview and editing
- [ ] Image viewing: zoom, rotate, crop, QR code recognition
- [ ] OCR language selection and region-based OCR
- [ ] Multi-window / pinned floating panel (Pinboard-style persistent placement)
- [ ] Backup file options: choose between embedding files and copying original files
- [ ] More list capabilities: drag-and-drop manual ordering, batch operations, expanded list icon set

## Longer term

- [ ] Touch ID / password lock, locked categories, timed expiry for sensitive items
- [ ] iCloud sync (requires an Apple Developer account and a CloudKit container)
- [ ] iOS keyboard extension, end-to-end sync
- [ ] Developer ID signing, Hardened Runtime, notarization, App Sandbox, auto-updates
- [ ] English localization, full VoiceOver labels
- [ ] Universal binary (arm64 + x86_64)
- [ ] Standalone architecture for an optional Windows version (Tauri 2 recommended, see [PACKAGING.md](PACKAGING.md))

## Non-goals (for now)

- Web version / accounts / paid licensing flows
- Introducing many third-party dependencies before the macOS prototype is stable
- Publishing Windows installers before the Windows core works

If you would like to claim one of these, please open an issue describing the use case and scope, or submit a PR following [DEVELOPMENT.md](DEVELOPMENT.md).
