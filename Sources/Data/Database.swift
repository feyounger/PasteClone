import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// A small SQLite wrapper tailored for the prototype. All database access is
/// serialized on a private queue; items are mirrored into an FTS5 trigram
/// table for substring search (with a LIKE fallback for very short tokens).
final class Database {
    static let shared = Database()

    private let queue = DispatchQueue(label: "com.local.PasteClone.database")
    private var db: OpaquePointer?

    private enum SQLValue {
        case text(String)
        case int64(Int64)
        case double(Double)
        case blob(Data)
        case null
    }

    private static let selectColumns = "i.id, i.type, i.created_at, i.updated_at, i.last_used_at, i.source_app_bundle, i.source_app_name, i.title, i.plain_text, i.search_text, i.rtf_data, i.html_data, i.image_path, i.file_paths, i.ocr_text, i.color_hex, i.is_pinned, i.is_snippet, i.content_hash, i.byte_size"

    // MARK: - Lifecycle

    init(path: String = AppPaths.dbURL.path) {
        AppPaths.ensureDirectories()
        queue.sync {
            var handle: OpaquePointer?
            let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
            if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
                let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
                fputs("[PasteClone][db] open failed: \(message)\n", stderr)
                if let handle { sqlite3_close(handle) }
                return
            }
            db = handle
            sqlite3_busy_timeout(handle, 3000)
            exec("PRAGMA foreign_keys=ON;")
            exec("PRAGMA journal_mode=WAL;")
            exec("PRAGMA synchronous=NORMAL;")
            migrate()
        }
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    private func migrate() {
        let version = scalarInt("PRAGMA user_version;") ?? 0

        if version < 1 {
            exec("""
            CREATE TABLE IF NOT EXISTS items (
                id TEXT PRIMARY KEY NOT NULL,
                type TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                last_used_at REAL NOT NULL,
                source_app_bundle TEXT,
                source_app_name TEXT,
                title TEXT,
                plain_text TEXT,
                search_text TEXT NOT NULL DEFAULT '',
                rtf_data BLOB,
                html_data BLOB,
                image_path TEXT,
                file_paths TEXT,
                ocr_text TEXT,
                color_hex TEXT,
                is_pinned INTEGER NOT NULL DEFAULT 0,
                is_snippet INTEGER NOT NULL DEFAULT 0,
                content_hash TEXT NOT NULL DEFAULT '',
                byte_size INTEGER NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS idx_items_sort ON items(is_pinned DESC, last_used_at DESC);
            CREATE INDEX IF NOT EXISTS idx_items_hash ON items(content_hash);
            CREATE INDEX IF NOT EXISTS idx_items_type ON items(type);
            CREATE VIRTUAL TABLE IF NOT EXISTS items_fts USING fts5(
                id UNINDEXED,
                search_text,
                tokenize='trigram'
            );
            PRAGMA user_version = 1;
            """)
        }

        if version < 2 {
            exec("""
            CREATE TABLE IF NOT EXISTS lists (
                id TEXT PRIMARY KEY NOT NULL,
                name TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS list_items (
                list_id TEXT NOT NULL,
                item_id TEXT NOT NULL,
                added_at REAL NOT NULL,
                PRIMARY KEY (list_id, item_id),
                FOREIGN KEY (list_id) REFERENCES lists(id) ON DELETE CASCADE,
                FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE CASCADE
            );
            CREATE INDEX IF NOT EXISTS idx_list_items_item ON list_items(item_id);
            CREATE INDEX IF NOT EXISTS idx_list_items_list ON list_items(list_id);
            CREATE TABLE IF NOT EXISTS smart_lists (
                id TEXT PRIMARY KEY NOT NULL,
                name TEXT NOT NULL,
                match_all INTEGER NOT NULL DEFAULT 1,
                rules_json TEXT NOT NULL DEFAULT '[]',
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );
            """)
            exec("PRAGMA user_version = 2;")
        }

        if version < 3 {
            exec("""
            ALTER TABLE lists ADD COLUMN color_hex TEXT;
            ALTER TABLE lists ADD COLUMN icon TEXT;
            ALTER TABLE lists ADD COLUMN sort_order REAL NOT NULL DEFAULT 0;
            UPDATE lists SET sort_order = created_at WHERE sort_order = 0;
            ALTER TABLE smart_lists ADD COLUMN color_hex TEXT;
            ALTER TABLE smart_lists ADD COLUMN icon TEXT;
            ALTER TABLE smart_lists ADD COLUMN sort_order REAL NOT NULL DEFAULT 0;
            UPDATE smart_lists SET sort_order = created_at WHERE sort_order = 0;
            ALTER TABLE list_items ADD COLUMN position REAL NOT NULL DEFAULT 0;
            UPDATE list_items SET position = added_at;
            PRAGMA user_version = 3;
            """)
        }

        if version < 2 {
            seedDefaultSmartListsLocked()
        }
    }

    // MARK: - Public API

    func fetchItems(
        filter: ItemFilter = .all,
        search: String = "",
        limit: Int = 500,
        scope: ListScope = .all,
        sourceAppBundle: String? = nil,
        dateFilter: DateFilter = .any,
        pinnedOnly: Bool = false
    ) -> [ClipboardItem] {
        queue.sync {
            var clauses: [String] = []
            var values: [SQLValue] = []

            switch filter {
            case .all:
                break
            case .text:
                clauses.append("i.is_snippet = 0 AND i.type = ?")
                values.append(.text(ClipType.text))
            case .link:
                clauses.append("i.is_snippet = 0 AND i.type = ?")
                values.append(.text(ClipType.link))
            case .image:
                clauses.append("i.is_snippet = 0 AND i.type = ?")
                values.append(.text(ClipType.image))
            case .file:
                clauses.append("i.is_snippet = 0 AND i.type = ?")
                values.append(.text(ClipType.file))
            case .snippet:
                clauses.append("i.is_snippet = 1")
            }

            switch scope {
            case .all:
                break
            case .custom(let id):
                clauses.append("i.id IN (SELECT item_id FROM list_items WHERE list_id = ?)")
                values.append(.text(id))
            case .smart(let id):
                if let smartList = fetchSmartListLocked(id: id) {
                    var ruleClauses: [String] = []
                    var ruleValues: [SQLValue] = []
                    for rule in smartList.rules {
                        if let clause = ruleClause(rule, values: &ruleValues) {
                            ruleClauses.append(clause)
                        }
                    }
                    if ruleClauses.isEmpty {
                        clauses.append("0")
                    } else {
                        let joiner = smartList.matchAll ? " AND " : " OR "
                        clauses.append("(" + ruleClauses.joined(separator: joiner) + ")")
                        values.append(contentsOf: ruleValues)
                    }
                } else {
                    clauses.append("0")
                }
            }

            let tokens = search
                .split(whereSeparator: \.isWhitespace)
                .map(String.init)

            for token in tokens {
                if token.unicodeScalars.count >= 3 {
                    clauses.append("i.id IN (SELECT id FROM items_fts WHERE items_fts MATCH ?)")
                    let escaped = token.replacingOccurrences(of: "\"", with: "\"\"")
                    values.append(.text("\"\(escaped)\""))
                } else {
                    clauses.append("i.search_text LIKE ? ESCAPE '\\'")
                    values.append(.text("%\(escapeLike(token))%"))
                }
            }

            if let sourceAppBundle, !sourceAppBundle.isEmpty {
                clauses.append("COALESCE(i.source_app_bundle, '') = ?")
                values.append(.text(sourceAppBundle))
            }
            if let cutoff = dateFilter.cutoff {
                clauses.append("i.last_used_at >= ?")
                values.append(.double(cutoff.timeIntervalSince1970))
            }
            if pinnedOnly {
                clauses.append("i.is_pinned = 1")
            }

            let whereSQL = clauses.isEmpty ? "" : "WHERE " + clauses.joined(separator: " AND ")
            var orderSQL = "ORDER BY i.is_pinned DESC, i.last_used_at DESC"
            var orderValues: [SQLValue] = []
            if case .custom(let listID) = scope {
                orderSQL = """
                    ORDER BY COALESCE((SELECT position FROM list_items li
                                       WHERE li.list_id = ? AND li.item_id = i.id), 0) ASC,
                             i.last_used_at DESC
                    """
                orderValues.append(.text(listID))
            }
            let sql = "SELECT \(Self.selectColumns) FROM items i \(whereSQL) \(orderSQL) LIMIT ?;"
            values.append(contentsOf: orderValues)
            values.append(.int64(Int64(max(1, limit))))
            return query(sql: sql, values: values)
        }
    }

    func item(id: String) -> ClipboardItem? {
        queue.sync {
            query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.id = ? LIMIT 1;",
                values: [.text(id)]
            ).first
        }
    }

    func itemByHash(_ hash: String) -> ClipboardItem? {
        queue.sync {
            query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.content_hash = ? AND i.is_snippet = 0 LIMIT 1;",
                values: [.text(hash)]
            ).first
        }
    }

    func countItems() -> Int {
        queue.sync { scalarInt("SELECT COUNT(*) FROM items;") ?? 0 }
    }

    func insertItem(_ item: ClipboardItem) {
        queue.sync { self.insertItemLocked(item) }
        notifyChange()
    }

    func touchItem(id: String) {
        queue.sync {
            let stmt = prepare("UPDATE items SET last_used_at = ?, updated_at = ? WHERE id = ?;")
            guard let stmt else { return }
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 1)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 2)
            bind(.text(id), to: stmt, index: 3)
            stepAndFinalize(stmt)
        }
        notifyChange()
    }

    func updateDuplicate(id: String, sourceBundle: String?, sourceName: String?) {
        queue.sync {
            let stmt = prepare("""
                UPDATE items SET last_used_at = ?, updated_at = ?,
                    source_app_bundle = COALESCE(?, source_app_bundle),
                    source_app_name = COALESCE(?, source_app_name)
                WHERE id = ?;
                """)
            guard let stmt else { return }
            let now = Date().timeIntervalSince1970
            bind(.double(now), to: stmt, index: 1)
            bind(.double(now), to: stmt, index: 2)
            bindOptionalText(sourceBundle, to: stmt, index: 3)
            bindOptionalText(sourceName, to: stmt, index: 4)
            bind(.text(id), to: stmt, index: 5)
            stepAndFinalize(stmt)
        }
        notifyChange()
    }

    @discardableResult
    func togglePinned(id: String) -> Bool {
        let result: Bool = queue.sync {
            guard let item = query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.id = ? LIMIT 1;",
                values: [.text(id)]
            ).first else { return false }
            let newValue = !item.isPinned
            let stmt = prepare("UPDATE items SET is_pinned = ?, updated_at = ? WHERE id = ?;")
            guard let stmt else { return item.isPinned }
            bind(.int64(newValue ? 1 : 0), to: stmt, index: 1)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 2)
            bind(.text(id), to: stmt, index: 3)
            stepAndFinalize(stmt)
            return newValue
        }
        notifyChange()
        return result
    }

    func addSnippet(title: String, content: String) -> ClipboardItem {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = ClipboardItem.makeText(
            content,
            sourceBundle: AppPaths.bundleIdentifier,
            sourceName: "片段",
            title: trimmedTitle.isEmpty ? "未命名片段" : trimmedTitle,
            isSnippet: true
        )
        insertItem(item)
        return item
    }

    func updateSnippet(id: String, title: String, content: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmedTitle.isEmpty ? "未命名片段" : trimmedTitle
        queue.sync {
            let searchText = [finalTitle, content].joined(separator: "\n")
            let hash = ContentHashing.sha256(strings: ["text", content.trimmingCharacters(in: .whitespacesAndNewlines), finalTitle])
            let stmt = prepare("""
                UPDATE items SET title = ?, plain_text = ?, search_text = ?, updated_at = ?,
                    content_hash = ?, byte_size = ?
                WHERE id = ?;
                """)
            guard let stmt else { return }
            exec("BEGIN IMMEDIATE;")
            bind(.text(finalTitle), to: stmt, index: 1)
            bindOptionalText(content.isEmpty ? nil : content, to: stmt, index: 2)
            bind(.text(searchText), to: stmt, index: 3)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 4)
            bind(.text(hash), to: stmt, index: 5)
            bind(.int64(Int64(content.utf8.count)), to: stmt, index: 6)
            bind(.text(id), to: stmt, index: 7)
            stepAndFinalize(stmt)
            replaceFTS(id: id, text: searchText)
            exec("COMMIT;")
        }
        notifyChange()
    }

    func updateOCR(itemID: String, ocrText: String) {
        queue.sync {
            guard let item = query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.id = ? LIMIT 1;",
                values: [.text(itemID)]
            ).first else { return }
            let searchText = [item.title ?? "", ocrText]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            let stmt = prepare("UPDATE items SET ocr_text = ?, search_text = ?, updated_at = ? WHERE id = ?;")
            guard let stmt else { return }
            exec("BEGIN IMMEDIATE;")
            bind(.text(ocrText), to: stmt, index: 1)
            bind(.text(searchText), to: stmt, index: 2)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 3)
            bind(.text(itemID), to: stmt, index: 4)
            stepAndFinalize(stmt)
            replaceFTS(id: itemID, text: searchText)
            exec("COMMIT;")
        }
        notifyChange()
    }

    @discardableResult
    func updateTextItem(id: String, title: String?, plainText: String) -> Bool {
        let success: Bool = queue.sync {
            guard query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.id = ? LIMIT 1;",
                values: [.text(id)]
            ).first != nil else { return false }
            let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let titleValue: String? = trimmedTitle.isEmpty ? nil : trimmedTitle
            let searchText = [titleValue ?? "", plainText]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
            let hash = ContentHashing.sha256(
                strings: ["text", plainText.trimmingCharacters(in: .whitespacesAndNewlines), titleValue ?? ""],
                datas: []
            )
            guard let stmt = prepare("""
                UPDATE items SET title = ?, plain_text = ?, search_text = ?, rtf_data = NULL,
                    html_data = NULL, color_hex = NULL, updated_at = ?, content_hash = ?, byte_size = ?
                WHERE id = ?;
                """) else { return false }
            exec("BEGIN IMMEDIATE;")
            bindOptionalText(titleValue, to: stmt, index: 1)
            bindOptionalText(plainText.isEmpty ? nil : plainText, to: stmt, index: 2)
            bind(.text(searchText), to: stmt, index: 3)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 4)
            bind(.text(hash), to: stmt, index: 5)
            bind(.int64(Int64(plainText.utf8.count)), to: stmt, index: 6)
            bind(.text(id), to: stmt, index: 7)
            stepAndFinalize(stmt)
            let changed = sqlite3_changes(db) > 0
            replaceFTS(id: id, text: searchText)
            exec("COMMIT;")
            return changed
        }
        if success { notifyChange() }
        return success
    }

    @discardableResult
    func updateTitle(id: String, title: String?) -> Bool {
        let success: Bool = queue.sync {
            guard let item = query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.id = ? LIMIT 1;",
                values: [.text(id)]
            ).first else { return false }
            let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let titleValue: String? = item.isSnippet
                ? (trimmed.isEmpty ? "未命名片段" : trimmed)
                : (trimmed.isEmpty ? nil : trimmed)
            let searchText = item.isSnippet
                ? [titleValue ?? "", item.plainText ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
                : [titleValue ?? "", item.plainText ?? "", item.ocrText ?? ""]
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")

            var hash = item.contentHash
            if item.isSnippet {
                hash = ContentHashing.sha256(
                    strings: ["text", (item.plainText ?? "").trimmingCharacters(in: .whitespacesAndNewlines), titleValue ?? ""],
                    datas: []
                )
            } else if item.plainText != nil, !item.isImage, !item.isFile {
                hash = ContentHashing.sha256(
                    strings: ["text", (item.plainText ?? "").trimmingCharacters(in: .whitespacesAndNewlines), titleValue ?? ""],
                    datas: [item.rtfData, item.htmlData].compactMap { $0 }
                )
            }

            guard let stmt = prepare("""
                UPDATE items SET title = ?, search_text = ?, content_hash = ?, updated_at = ?
                WHERE id = ?;
                """) else { return false }
            exec("BEGIN IMMEDIATE;")
            bindOptionalText(titleValue, to: stmt, index: 1)
            bind(.text(searchText), to: stmt, index: 2)
            bind(.text(hash), to: stmt, index: 3)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 4)
            bind(.text(id), to: stmt, index: 5)
            stepAndFinalize(stmt)
            let changed = sqlite3_changes(db) > 0
            replaceFTS(id: id, text: searchText)
            exec("COMMIT;")
            return changed
        }
        if success { notifyChange() }
        return success
    }

    func addTextItem(title: String?, text: String) -> ClipboardItem {
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let item = ClipboardItem.makeText(
            text,
            sourceBundle: AppPaths.bundleIdentifier,
            sourceName: "PasteClone",
            title: trimmedTitle.isEmpty ? nil : trimmedTitle
        )
        insertItem(item)
        return item
    }

    /// Removes unpinned, non-snippet history older than `retentionDays` and
    /// trims the history to `maxItems`. Pinned items and snippets are kept.
    @discardableResult
    func cleanup(retentionDays: Int, maxItems: Int) -> Int {
        let removed: Int = queue.sync {
            exec("BEGIN IMMEDIATE;")
            var removedCount = 0

            if retentionDays > 0 {
                let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86_400).timeIntervalSince1970
                let ids = queryIDs(
                    "SELECT id FROM items WHERE is_pinned = 0 AND is_snippet = 0 AND last_used_at < ?;",
                    values: [.double(cutoff)]
                )
                for id in ids {
                    if deleteItemLocked(id: id) { removedCount += 1 }
                }
            }

            if maxItems > 0 {
                let count = scalarInt("SELECT COUNT(*) FROM items WHERE is_pinned = 0 AND is_snippet = 0;") ?? 0
                if count > maxItems {
                    let extra = count - maxItems
                    let ids = queryIDs(
                        "SELECT id FROM items WHERE is_pinned = 0 AND is_snippet = 0 ORDER BY last_used_at ASC LIMIT ?;",
                        values: [.int64(Int64(extra))]
                    )
                    for id in ids {
                        if deleteItemLocked(id: id) { removedCount += 1 }
                    }
                }
            }

            exec("COMMIT;")
            return removedCount
        }
        if removed > 0 { notifyChange() }
        return removed
    }

    @discardableResult
    func deleteItem(id: String) -> Bool {
        let deleted: Bool = queue.sync {
            exec("BEGIN IMMEDIATE;")
            let result = deleteItemLocked(id: id)
            exec("COMMIT;")
            return result
        }
        if deleted { notifyChange() }
        return deleted
    }

    @discardableResult
    func deleteUnpinnedHistory() -> Int {
        let removed: Int = queue.sync {
            let rows = query(
                sql: "SELECT \(Self.selectColumns) FROM items i WHERE i.is_pinned = 0 AND i.is_snippet = 0;",
                values: []
            )
            guard !rows.isEmpty else { return 0 }
            exec("BEGIN IMMEDIATE;")
            var count = 0
            for row in rows {
                if deleteItemLocked(id: row.id) { count += 1 }
            }
            exec("COMMIT;")
            return count
        }
        if removed > 0 { notifyChange() }
        return removed
    }

    // MARK: - Lists

    func fetchLists() -> [CustomList] {
        queue.sync { fetchListsLocked() }
    }

    func fetchSmartLists() -> [SmartList] {
        queue.sync { fetchSmartListsLocked() }
    }

    func uniqueListName(base: String) -> String {
        queue.sync {
            var candidate = base
            var suffix = 2
            while listNameExistsLocked(name: candidate) {
                candidate = "\(base) \(suffix)"
                suffix += 1
            }
            return candidate
        }
    }

    func createList(name: String, colorHex: String? = nil, icon: String? = nil) -> CustomList? {
        let created: CustomList? = queue.sync {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !listNameExistsLocked(name: trimmed) else { return nil }
            let now = Date()
            let list = CustomList(
                id: UUID().uuidString,
                name: trimmed,
                createdAt: now,
                updatedAt: now,
                colorHex: colorHex,
                icon: icon,
                sortOrder: now.timeIntervalSince1970
            )
            guard let stmt = prepare("""
                INSERT INTO lists (id, name, created_at, updated_at, color_hex, icon, sort_order)
                VALUES (?, ?, ?, ?, ?, ?, ?);
                """) else { return nil }
            bind(.text(list.id), to: stmt, index: 1)
            bind(.text(list.name), to: stmt, index: 2)
            bind(.double(list.createdAt.timeIntervalSince1970), to: stmt, index: 3)
            bind(.double(list.updatedAt.timeIntervalSince1970), to: stmt, index: 4)
            bindOptionalText(list.colorHex, to: stmt, index: 5)
            bindOptionalText(list.icon, to: stmt, index: 6)
            bind(.double(list.sortOrder), to: stmt, index: 7)
            return execute(stmt) ? list : nil
        }
        if created != nil { notifyListsChange() }
        return created
    }

    @discardableResult
    func renameList(id: String, name: String) -> Bool {
        let success: Bool = queue.sync {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !listNameExistsLocked(name: trimmed, excludingCustomID: id) else { return false }
            guard let stmt = prepare("UPDATE lists SET name = ?, updated_at = ? WHERE id = ?;") else { return false }
            bind(.text(trimmed), to: stmt, index: 1)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 2)
            bind(.text(id), to: stmt, index: 3)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if success { notifyListsChange() }
        return success
    }

    @discardableResult
    func deleteList(id: String) -> Bool {
        let deleted: Bool = queue.sync {
            guard let stmt = prepare("DELETE FROM lists WHERE id = ?;") else { return false }
            bind(.text(id), to: stmt, index: 1)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if deleted { notifyListsChange() }
        return deleted
    }

    func createSmartList(name: String, matchAll: Bool, rules: [SmartListRule]) -> SmartList? {
        let created: SmartList? = queue.sync {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !listNameExistsLocked(name: trimmed) else { return nil }
            let now = Date()
            let list = SmartList(
                id: UUID().uuidString,
                name: trimmed,
                matchAll: matchAll,
                rules: rules,
                createdAt: now,
                updatedAt: now,
                colorHex: nil,
                icon: "bolt.fill",
                sortOrder: now.timeIntervalSince1970
            )
            return insertSmartListLocked(list) ? list : nil
        }
        if created != nil { notifyListsChange() }
        return created
    }

    @discardableResult
    func updateSmartList(id: String, name: String, matchAll: Bool, rules: [SmartListRule]) -> Bool {
        let success: Bool = queue.sync {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !listNameExistsLocked(name: trimmed, excludingSmartID: id) else { return false }
            guard let stmt = prepare("""
                UPDATE smart_lists SET name = ?, match_all = ?, rules_json = ?, updated_at = ?
                WHERE id = ?;
                """) else { return false }
            bind(.text(trimmed), to: stmt, index: 1)
            bind(.int64(matchAll ? 1 : 0), to: stmt, index: 2)
            bind(.text(encodeRules(rules)), to: stmt, index: 3)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 4)
            bind(.text(id), to: stmt, index: 5)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if success { notifyListsChange() }
        return success
    }

    @discardableResult
    func updateListAppearance(id: String, smart: Bool, colorHex: String?, icon: String?) -> Bool {
        let table = smart ? "smart_lists" : "lists"
        let success: Bool = queue.sync {
            guard let stmt = prepare("""
                UPDATE \(table) SET color_hex = ?, icon = ?, updated_at = ? WHERE id = ?;
                """) else { return false }
            bindOptionalText(colorHex, to: stmt, index: 1)
            bindOptionalText(icon, to: stmt, index: 2)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 3)
            bind(.text(id), to: stmt, index: 4)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if success { notifyListsChange() }
        return success
    }

    @discardableResult
    func moveList(id: String, smart: Bool, up: Bool) -> Bool {
        let table = smart ? "smart_lists" : "lists"
        let success: Bool = queue.sync {
            var ids: [String] = []
            if let stmt = prepare("""
                SELECT id FROM \(table) ORDER BY sort_order ASC, created_at ASC, name ASC;
                """) {
                defer { sqlite3_finalize(stmt) }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let id = colString(stmt, 0) { ids.append(id) }
                }
            }
            guard let index = ids.firstIndex(of: id) else { return false }
            let target = index + (up ? -1 : 1)
            guard ids.indices.contains(target) else { return false }
            ids.swapAt(index, target)
            exec("BEGIN IMMEDIATE;")
            for (position, rowID) in ids.enumerated() {
                guard let stmt = prepare("UPDATE \(table) SET sort_order = ? WHERE id = ?;") else { continue }
                bind(.double(Double(position + 1)), to: stmt, index: 1)
                bind(.text(rowID), to: stmt, index: 2)
                stepAndFinalize(stmt)
            }
            exec("COMMIT;")
            return true
        }
        if success { notifyListsChange() }
        return success
    }

    @discardableResult
    func deleteSmartList(id: String) -> Bool {
        let deleted: Bool = queue.sync {
            guard let stmt = prepare("DELETE FROM smart_lists WHERE id = ?;") else { return false }
            bind(.text(id), to: stmt, index: 1)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if deleted { notifyListsChange() }
        return deleted
    }

    @discardableResult
    func addItemToList(itemID: String, listID: String) -> Bool {
        let changed: Bool = queue.sync {
            let nextPosition = (scalarInt(
                "SELECT COALESCE(MAX(position), 0) + 1 FROM list_items WHERE list_id = ?;",
                values: [.text(listID)]
            ) ?? 1)
            guard let stmt = prepare("""
                INSERT OR IGNORE INTO list_items (list_id, item_id, added_at, position)
                VALUES (?, ?, ?, ?);
                """) else { return false }
            bind(.text(listID), to: stmt, index: 1)
            bind(.text(itemID), to: stmt, index: 2)
            bind(.double(Date().timeIntervalSince1970), to: stmt, index: 3)
            bind(.double(Double(nextPosition)), to: stmt, index: 4)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if changed { notifyListsChange() }
        return changed
    }

    @discardableResult
    func moveItemInList(listID: String, itemID: String, up: Bool) -> Bool {
        let changed: Bool = queue.sync {
            var ids: [String] = []
            if let stmt = prepare("""
                SELECT item_id FROM list_items WHERE list_id = ?
                ORDER BY position ASC, added_at ASC;
                """) {
                defer { sqlite3_finalize(stmt) }
                bind(.text(listID), to: stmt, index: 1)
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if let id = colString(stmt, 0) { ids.append(id) }
                }
            }
            guard let index = ids.firstIndex(of: itemID) else { return false }
            let target = index + (up ? -1 : 1)
            guard ids.indices.contains(target) else { return false }
            ids.swapAt(index, target)
            exec("BEGIN IMMEDIATE;")
            for (position, rowID) in ids.enumerated() {
                guard let stmt = prepare("""
                    UPDATE list_items SET position = ? WHERE list_id = ? AND item_id = ?;
                    """) else { continue }
                bind(.double(Double(position + 1)), to: stmt, index: 1)
                bind(.text(listID), to: stmt, index: 2)
                bind(.text(rowID), to: stmt, index: 3)
                stepAndFinalize(stmt)
            }
            exec("COMMIT;")
            return true
        }
        if changed { notifyListsChange() }
        return changed
    }

    @discardableResult
    func removeItemFromList(itemID: String, listID: String) -> Bool {
        let changed: Bool = queue.sync {
            guard let stmt = prepare("DELETE FROM list_items WHERE list_id = ? AND item_id = ?;") else { return false }
            bind(.text(listID), to: stmt, index: 1)
            bind(.text(itemID), to: stmt, index: 2)
            guard execute(stmt) else { return false }
            return sqlite3_changes(db) > 0
        }
        if changed { notifyListsChange() }
        return changed
    }

    func itemListMemberships(itemID: String) -> Set<String> {
        queue.sync {
            let sql = "SELECT list_id FROM list_items WHERE item_id = ?;"
            guard let stmt = prepare(sql) else { return [] }
            defer { sqlite3_finalize(stmt) }
            bind(.text(itemID), to: stmt, index: 1)
            var ids = Set<String>()
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let id = colString(stmt, 0) { ids.insert(id) }
            }
            return ids
        }
    }

    func listItemCount(listID: String) -> Int {
        queue.sync {
            scalarInt("SELECT COUNT(*) FROM list_items WHERE list_id = ?;", values: [.text(listID)]) ?? 0
        }
    }

    func knownApps() -> [KnownApp] {
        queue.sync {
            let sql = """
                SELECT source_app_bundle, MAX(source_app_name)
                FROM items
                WHERE source_app_bundle IS NOT NULL AND source_app_bundle <> ''
                  AND source_app_bundle <> ?
                GROUP BY source_app_bundle
                ORDER BY MIN(source_app_name) COLLATE NOCASE;
                """
            guard let stmt = prepare(sql) else { return [] }
            defer { sqlite3_finalize(stmt) }
            bind(.text(AppPaths.bundleIdentifier), to: stmt, index: 1)
            var apps: [KnownApp] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                let bundle = colString(stmt, 0) ?? ""
                let name = colString(stmt, 1) ?? bundle
                guard !bundle.isEmpty else { continue }
                apps.append(KnownApp(bundleID: bundle, name: name.isEmpty ? bundle : name))
            }
            return apps
        }
    }

    // MARK: - Insert/delete internals

    private func insertItemLocked(_ item: ClipboardItem) {
        let sql = """
            INSERT INTO items (
                id, type, created_at, updated_at, last_used_at, source_app_bundle,
                source_app_name, title, plain_text, search_text, rtf_data, html_data,
                image_path, file_paths, ocr_text, color_hex, is_pinned, is_snippet,
                content_hash, byte_size
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
            """
        exec("BEGIN IMMEDIATE;")
        if let stmt = prepare(sql) {
            bind(.text(item.id), to: stmt, index: 1)
            bind(.text(item.type), to: stmt, index: 2)
            bind(.double(item.createdAt.timeIntervalSince1970), to: stmt, index: 3)
            bind(.double(item.updatedAt.timeIntervalSince1970), to: stmt, index: 4)
            bind(.double(item.lastUsedAt.timeIntervalSince1970), to: stmt, index: 5)
            bindOptionalText(item.sourceAppBundle, to: stmt, index: 6)
            bindOptionalText(item.sourceAppName, to: stmt, index: 7)
            bindOptionalText(item.title, to: stmt, index: 8)
            bindOptionalText(item.plainText, to: stmt, index: 9)
            bind(.text(item.searchText), to: stmt, index: 10)
            bindOptionalBlob(item.rtfData, to: stmt, index: 11)
            bindOptionalBlob(item.htmlData, to: stmt, index: 12)
            bindOptionalText(item.imagePath, to: stmt, index: 13)
            bind(.text(Self.encodeFilePaths(item.filePaths)), to: stmt, index: 14)
            bindOptionalText(item.ocrText, to: stmt, index: 15)
            bindOptionalText(item.colorHex, to: stmt, index: 16)
            bind(.int64(item.isPinned ? 1 : 0), to: stmt, index: 17)
            bind(.int64(item.isSnippet ? 1 : 0), to: stmt, index: 18)
            bind(.text(item.contentHash), to: stmt, index: 19)
            bind(.int64(Int64(item.byteSize)), to: stmt, index: 20)
            stepAndFinalize(stmt)
            replaceFTS(id: item.id, text: item.searchText)
        }
        exec("COMMIT;")
    }

    private func deleteItemLocked(id: String) -> Bool {
        var imagePath: String?
        var didDelete = false
        if let stmt = prepare("SELECT image_path FROM items WHERE id = ? LIMIT 1;") {
            bind(.text(id), to: stmt, index: 1)
            if sqlite3_step(stmt) == SQLITE_ROW {
                imagePath = colString(stmt, 0)
            }
            sqlite3_finalize(stmt)
        }
        if let stmt = prepare("DELETE FROM items WHERE id = ?;") {
            bind(.text(id), to: stmt, index: 1)
            stepAndFinalize(stmt)
            didDelete = sqlite3_changes(db) > 0
        }
        if let stmt = prepare("DELETE FROM items_fts WHERE id = ?;") {
            bind(.text(id), to: stmt, index: 1)
            stepAndFinalize(stmt)
        }
        if didDelete, let imagePath, !imagePath.isEmpty {
            try? FileManager.default.removeItem(atPath: imagePath)
        }
        return didDelete
    }

    private func replaceFTS(id: String, text: String) {
        if let delete = prepare("DELETE FROM items_fts WHERE id = ?;") {
            bind(.text(id), to: delete, index: 1)
            stepAndFinalize(delete)
        }
        if let insert = prepare("INSERT INTO items_fts (id, search_text) VALUES (?, ?);") {
            bind(.text(id), to: insert, index: 1)
            bind(.text(text), to: insert, index: 2)
            stepAndFinalize(insert)
        }
    }

    // MARK: - SQLite helpers

    private func exec(_ sql: String) {
        var errorMessage: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errorMessage) != SQLITE_OK {
            if let errorMessage {
                fputs("[PasteClone][db] exec error: \(String(cString: errorMessage))\n", stderr)
                sqlite3_free(errorMessage)
            }
        }
    }

    private func prepare(_ sql: String) -> OpaquePointer? {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            fputs("[PasteClone][db] prepare error: \(String(cString: sqlite3_errmsg(db)))\n", stderr)
            return nil
        }
        return stmt
    }

    private func bind(_ value: SQLValue, to stmt: OpaquePointer?, index: Int32) {
        guard let stmt else { return }
        switch value {
        case .text(let string):
            _ = string.withCString { sqlite3_bind_text(stmt, index, $0, -1, sqliteTransient) }
        case .int64(let value):
            sqlite3_bind_int64(stmt, index, value)
        case .double(let value):
            sqlite3_bind_double(stmt, index, value)
        case .blob(let data):
            _ = data.withUnsafeBytes { buffer in
                sqlite3_bind_blob(stmt, index, buffer.baseAddress, Int32(data.count), sqliteTransient)
            }
        case .null:
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalText(_ value: String?, to stmt: OpaquePointer?, index: Int32) {
        guard let stmt else { return }
        if let value {
            _ = value.withCString { sqlite3_bind_text(stmt, index, $0, -1, sqliteTransient) }
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindOptionalBlob(_ value: Data?, to stmt: OpaquePointer?, index: Int32) {
        guard let stmt else { return }
        if let value {
            _ = value.withUnsafeBytes { buffer in
                sqlite3_bind_blob(stmt, index, buffer.baseAddress, Int32(value.count), sqliteTransient)
            }
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func stepAndFinalize(_ stmt: OpaquePointer?) {
        guard let stmt else { return }
        let result = sqlite3_step(stmt)
        if result != SQLITE_DONE && result != SQLITE_ROW {
            fputs("[PasteClone][db] step error: \(String(cString: sqlite3_errmsg(db)))\n", stderr)
        }
        sqlite3_finalize(stmt)
    }

    private func query(sql: String, values: [SQLValue]) -> [ClipboardItem] {
        guard let stmt = prepare(sql) else { return [] }
        defer { sqlite3_finalize(stmt) }
        for (offset, value) in values.enumerated() {
            bind(value, to: stmt, index: Int32(offset + 1))
        }
        var items: [ClipboardItem] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            items.append(itemFromRow(stmt))
        }
        return items
    }

    private func queryIDs(_ sql: String, values: [SQLValue] = []) -> [String] {
        guard let stmt = prepare(sql) else { return [] }
        defer { sqlite3_finalize(stmt) }
        for (offset, value) in values.enumerated() {
            bind(value, to: stmt, index: Int32(offset + 1))
        }
        var ids: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let id = colString(stmt, 0) { ids.append(id) }
        }
        return ids
    }

    @discardableResult
    private func execute(_ stmt: OpaquePointer?) -> Bool {
        guard let stmt else { return false }
        let result = sqlite3_step(stmt)
        if result != SQLITE_DONE {
            fputs("[PasteClone][db] execute error: \(String(cString: sqlite3_errmsg(db)))\n", stderr)
        }
        sqlite3_finalize(stmt)
        return result == SQLITE_DONE
    }

    private func scalarInt(_ sql: String) -> Int? {
        guard let stmt = prepare(sql) else { return nil }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return Int(sqlite3_column_int64(stmt, 0))
    }

    private func scalarInt(_ sql: String, values: [SQLValue]) -> Int? {
        guard let stmt = prepare(sql) else { return nil }
        defer { sqlite3_finalize(stmt) }
        for (offset, value) in values.enumerated() {
            bind(value, to: stmt, index: Int32(offset + 1))
        }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return Int(sqlite3_column_int64(stmt, 0))
    }

    // MARK: - List helpers

    private func fetchListsLocked() -> [CustomList] {
        let sql = """
            SELECT id, name, created_at, updated_at, color_hex, icon, sort_order
            FROM lists ORDER BY sort_order ASC, created_at ASC, name ASC;
            """
        guard let stmt = prepare(sql) else { return [] }
        defer { sqlite3_finalize(stmt) }
        var lists: [CustomList] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = colString(stmt, 0) ?? ""
            let name = colString(stmt, 1) ?? ""
            guard !id.isEmpty else { continue }
            lists.append(CustomList(
                id: id,
                name: name,
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2)),
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 3)),
                colorHex: colString(stmt, 4),
                icon: colString(stmt, 5),
                sortOrder: sqlite3_column_double(stmt, 6)
            ))
        }
        return lists
    }

    private func fetchSmartListsLocked() -> [SmartList] {
        let sql = """
            SELECT id, name, match_all, rules_json, created_at, updated_at, color_hex, icon, sort_order
            FROM smart_lists ORDER BY sort_order ASC, created_at ASC, name ASC;
            """
        guard let stmt = prepare(sql) else { return [] }
        defer { sqlite3_finalize(stmt) }
        var lists: [SmartList] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = colString(stmt, 0) ?? ""
            guard !id.isEmpty else { continue }
            lists.append(SmartList(
                id: id,
                name: colString(stmt, 1) ?? "",
                matchAll: sqlite3_column_int(stmt, 2) != 0,
                rules: decodeRules(colString(stmt, 3) ?? "[]"),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4)),
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)),
                colorHex: colString(stmt, 6),
                icon: colString(stmt, 7),
                sortOrder: sqlite3_column_double(stmt, 8)
            ))
        }
        return lists
    }

    private func fetchSmartListLocked(id: String) -> SmartList? {
        let sql = """
            SELECT id, name, match_all, rules_json, created_at, updated_at, color_hex, icon, sort_order
            FROM smart_lists WHERE id = ? LIMIT 1;
            """
        guard let stmt = prepare(sql) else { return nil }
        defer { sqlite3_finalize(stmt) }
        bind(.text(id), to: stmt, index: 1)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return SmartList(
            id: colString(stmt, 0) ?? id,
            name: colString(stmt, 1) ?? "",
            matchAll: sqlite3_column_int(stmt, 2) != 0,
            rules: decodeRules(colString(stmt, 3) ?? "[]"),
            createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4)),
            updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 5)),
            colorHex: colString(stmt, 6),
            icon: colString(stmt, 7),
            sortOrder: sqlite3_column_double(stmt, 8)
        )
    }

    @discardableResult
    private func insertSmartListLocked(_ list: SmartList) -> Bool {
        guard let stmt = prepare("""
            INSERT OR IGNORE INTO smart_lists
                (id, name, match_all, rules_json, created_at, updated_at, color_hex, icon, sort_order)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
            """) else { return false }
        bind(.text(list.id), to: stmt, index: 1)
        bind(.text(list.name), to: stmt, index: 2)
        bind(.int64(list.matchAll ? 1 : 0), to: stmt, index: 3)
        bind(.text(encodeRules(list.rules)), to: stmt, index: 4)
        bind(.double(list.createdAt.timeIntervalSince1970), to: stmt, index: 5)
        bind(.double(list.updatedAt.timeIntervalSince1970), to: stmt, index: 6)
        bindOptionalText(list.colorHex, to: stmt, index: 7)
        bindOptionalText(list.icon, to: stmt, index: 8)
        bind(.double(list.sortOrder), to: stmt, index: 9)
        return execute(stmt)
    }

    @discardableResult
    func restoreBackup(
        items: [ClipboardItem],
        lists: [CustomList],
        smartLists: [SmartList],
        memberships: [String: [String]]
    ) -> Int {
        var insertedItems = 0
        queue.sync {
            for item in items {
                let exists = scalarInt("SELECT COUNT(*) FROM items WHERE id = ?;", values: [.text(item.id)]) ?? 0
                if exists == 0 {
                    insertItemLocked(item)
                    insertedItems += 1
                }
            }

            exec("BEGIN IMMEDIATE;")
            for list in lists {
                guard let stmt = prepare("""
                    INSERT OR IGNORE INTO lists
                        (id, name, created_at, updated_at, color_hex, icon, sort_order)
                    VALUES (?, ?, ?, ?, ?, ?, ?);
                    """) else { continue }
                bind(.text(list.id), to: stmt, index: 1)
                bind(.text(list.name), to: stmt, index: 2)
                bind(.double(list.createdAt.timeIntervalSince1970), to: stmt, index: 3)
                bind(.double(list.updatedAt.timeIntervalSince1970), to: stmt, index: 4)
                bindOptionalText(list.colorHex, to: stmt, index: 5)
                bindOptionalText(list.icon, to: stmt, index: 6)
                bind(.double(list.sortOrder), to: stmt, index: 7)
                stepAndFinalize(stmt)
            }
            for (listID, itemIDs) in memberships {
                for (position, itemID) in itemIDs.enumerated() {
                    let exists = scalarInt("SELECT COUNT(*) FROM items WHERE id = ?;", values: [.text(itemID)]) ?? 0
                    guard exists > 0 else { continue }
                    guard let stmt = prepare("""
                        INSERT OR IGNORE INTO list_items (list_id, item_id, added_at, position)
                        VALUES (?, ?, ?, ?);
                        """) else { continue }
                    bind(.text(listID), to: stmt, index: 1)
                    bind(.text(itemID), to: stmt, index: 2)
                    bind(.double(Date().timeIntervalSince1970), to: stmt, index: 3)
                    bind(.double(Double(position + 1)), to: stmt, index: 4)
                    stepAndFinalize(stmt)
                }
            }
            for list in smartLists {
                let exists = scalarInt(
                    "SELECT COUNT(*) FROM smart_lists WHERE id = ?;",
                    values: [.text(list.id)]
                ) ?? 0
                if exists == 0 {
                    _ = insertSmartListLocked(list)
                }
            }
            exec("COMMIT;")
        }
        notifyChange()
        notifyListsChange()
        return insertedItems
    }

    private func listNameExistsLocked(
        name: String,
        excludingCustomID: String? = nil,
        excludingSmartID: String? = nil
    ) -> Bool {
        if let stmt = prepare("SELECT 1 FROM lists WHERE name = ? COLLATE NOCASE AND id <> ? LIMIT 1;") {
            bind(.text(name), to: stmt, index: 1)
            bind(.text(excludingCustomID ?? ""), to: stmt, index: 2)
            let exists = sqlite3_step(stmt) == SQLITE_ROW
            sqlite3_finalize(stmt)
            if exists { return true }
        }
        if let stmt = prepare("SELECT 1 FROM smart_lists WHERE name = ? COLLATE NOCASE AND id <> ? LIMIT 1;") {
            bind(.text(name), to: stmt, index: 1)
            bind(.text(excludingSmartID ?? ""), to: stmt, index: 2)
            let exists = sqlite3_step(stmt) == SQLITE_ROW
            sqlite3_finalize(stmt)
            if exists { return true }
        }
        return false
    }

    private func seedDefaultSmartListsLocked() {
        guard (scalarInt("SELECT COUNT(*) FROM smart_lists;") ?? 0) == 0 else { return }
        let now = Date()
        let recent = SmartList(
            id: UUID().uuidString,
            name: "最近 7 天",
            matchAll: true,
            rules: [SmartListRule(field: .date, op: .withinDays, value: "7")],
            createdAt: now,
            updatedAt: now
        )
        let images = SmartList(
            id: UUID().uuidString,
            name: "图片",
            matchAll: true,
            rules: [SmartListRule(field: .type, op: .equals, value: ClipType.image)],
            createdAt: now.addingTimeInterval(1),
            updatedAt: now.addingTimeInterval(1)
        )
        _ = insertSmartListLocked(recent)
        _ = insertSmartListLocked(images)
    }

    private func ruleClause(_ rule: SmartListRule, values: inout [SQLValue]) -> String? {
        switch rule.field {
        case .app:
            values.append(.text(rule.value))
            return rule.op == .notEquals
                ? "COALESCE(i.source_app_bundle, '') COLLATE NOCASE <> ?"
                : "COALESCE(i.source_app_bundle, '') COLLATE NOCASE = ?"
        case .type:
            if rule.value == "snippet" {
                return rule.op == .notEquals ? "i.is_snippet = 0" : "i.is_snippet = 1"
            }
            values.append(.text(rule.value))
            return rule.op == .notEquals ? "i.type <> ?" : "i.type = ?"
        case .text:
            values.append(.text("%\(escapeLike(rule.value))%"))
            return rule.op == .notContains
                ? "i.search_text NOT LIKE ? ESCAPE '\\'"
                : "i.search_text LIKE ? ESCAPE '\\'"
        case .date:
            if rule.op == .today {
                values.append(.double(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970))
                return "i.last_used_at >= ?"
            }
            let days = max(1, Int(rule.value) ?? 7)
            let cutoff = Date().addingTimeInterval(-Double(days) * 86_400).timeIntervalSince1970
            values.append(.double(cutoff))
            return rule.op == .olderThanDays ? "i.last_used_at < ?" : "i.last_used_at >= ?"
        case .pinned:
            return rule.value == "0" ? "i.is_pinned = 0" : "i.is_pinned = 1"
        }
    }

    private func encodeRules(_ rules: [SmartListRule]) -> String {
        guard let data = try? JSONEncoder().encode(rules),
              let string = String(data: data, encoding: .utf8) else { return "[]" }
        return string
    }

    private func decodeRules(_ json: String) -> [SmartListRule] {
        guard let data = json.data(using: .utf8),
              let rules = try? JSONDecoder().decode([SmartListRule].self, from: data) else { return [] }
        return rules
    }

    private func itemFromRow(_ stmt: OpaquePointer?) -> ClipboardItem {
        let id = colString(stmt, 0) ?? ""
        let type = colString(stmt, 1) ?? ClipType.text
        let createdAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2))
        let updatedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 3))
        let lastUsedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
        let sourceBundle = colString(stmt, 5)
        let sourceName = colString(stmt, 6)
        let title = colString(stmt, 7)
        let plainText = colString(stmt, 8)
        let searchText = colString(stmt, 9) ?? ""
        let rtfData = colBlob(stmt, 10)
        let htmlData = colBlob(stmt, 11)
        let imagePath = colString(stmt, 12)
        let filePathsString = colString(stmt, 13)
        let filePaths = filePathsString
            .flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) } ?? []
        let ocrText = colString(stmt, 14)
        let colorHex = colString(stmt, 15)
        let isPinned = sqlite3_column_int(stmt, 16) != 0
        let isSnippet = sqlite3_column_int(stmt, 17) != 0
        let contentHash = colString(stmt, 18) ?? ""
        let byteSize = Int(sqlite3_column_int64(stmt, 19))

        return ClipboardItem(
            id: id,
            type: type,
            createdAt: createdAt,
            updatedAt: updatedAt,
            lastUsedAt: lastUsedAt,
            sourceAppBundle: sourceBundle,
            sourceAppName: sourceName,
            title: title,
            plainText: plainText,
            searchText: searchText,
            rtfData: rtfData,
            htmlData: htmlData,
            imagePath: imagePath,
            filePaths: filePaths,
            ocrText: ocrText,
            colorHex: colorHex,
            isPinned: isPinned,
            isSnippet: isSnippet,
            contentHash: contentHash,
            byteSize: byteSize
        )
    }

    private func colString(_ stmt: OpaquePointer?, _ index: Int32) -> String? {
        guard let stmt, sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        guard let cString = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: cString)
    }

    private func colBlob(_ stmt: OpaquePointer?, _ index: Int32) -> Data? {
        guard let stmt, sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, index))
        guard count > 0, let bytes = sqlite3_column_blob(stmt, index) else { return nil }
        return Data(bytes: bytes, count: count)
    }

    private func escapeLike(_ string: String) -> String {
        string
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    private static func encodeFilePaths(_ paths: [String]) -> String {
        guard let data = try? JSONEncoder().encode(paths),
              let string = String(data: data, encoding: .utf8) else { return "[]" }
        return string
    }

    private func notifyChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .itemsDidChange, object: nil)
        }
    }

    private func notifyListsChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .listsDidChange, object: nil)
        }
    }
}
