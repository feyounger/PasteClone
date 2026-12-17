import Foundation
import AppKit

private struct BackupFile: Codable {
    let format: String
    let version: Int
    let exportedAt: Date
    let items: [ClipboardItem]
    let lists: [CustomList]
    let smartLists: [SmartList]
    let memberships: [String: [String]]
    let imageData: [String: Data]
}

struct BackupImportSummary {
    let newlyImportedItems: Int
    let totalBackupItems: Int
    let listCount: Int
}

enum BackupError: LocalizedError {
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "这不是有效的 PasteClone 备份文件。"
        }
    }
}

enum BackupService {
    /// Exports items, lists, smart lists and image payloads as JSON.
    @discardableResult
    static func export(to url: URL) throws -> Int {
        let db = Database.shared
        let items = db.fetchItems(limit: 1_000_000)
        let lists = db.fetchLists()
        let smartLists = db.fetchSmartLists()
        var memberships: [String: [String]] = [:]
        for list in lists {
            memberships[list.id] = db.fetchItems(limit: 1_000_000, scope: .custom(list.id)).map(\.id)
        }
        var imageData: [String: Data] = [:]
        for item in items {
            guard let path = item.imagePath,
                  let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { continue }
            imageData[item.id] = data
        }

        let backup = BackupFile(
            format: "PasteClone.Backup",
            version: 1,
            exportedAt: Date(),
            items: items,
            lists: lists,
            smartLists: smartLists,
            memberships: memberships,
            imageData: imageData
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        let data = try encoder.encode(backup)
        try data.write(to: url, options: .atomic)
        return items.count
    }

    /// Merges a backup into the current library without deleting anything.
    /// Existing items and lists with the same IDs are left untouched.
    @discardableResult
    static func importBackup(from url: URL) throws -> BackupImportSummary {
        let data = try Data(contentsOf: url)
        guard let backup = try? JSONDecoder().decode(BackupFile.self, from: data),
              backup.format == "PasteClone.Backup",
              backup.version <= 1 else {
            throw BackupError.invalidFormat
        }

        AppPaths.ensureDirectories()
        var items = backup.items
        for index in items.indices {
            let id = items[index].id
            if let imageData = backup.imageData[id] {
                let filename = items[index].imagePath
                    .map { URL(fileURLWithPath: $0).lastPathComponent }
                    ?? "\(id).png"
                let fileURL = AppPaths.imagesDir.appendingPathComponent(filename)
                try? imageData.write(to: fileURL, options: .atomic)
                items[index].imagePath = fileURL.path
            }
        }

        // Lists are globally name-unique. If a backup from another Mac meets
        // existing lists (for example the seeded smart lists), give the
        // imported copy a numbered name instead of duplicating the name.
        var importedLists = backup.lists
        var importedSmartLists = backup.smartLists
        var usedNames = Set(
            (Database.shared.fetchLists().map(\.name)
                + Database.shared.fetchSmartLists().map(\.name))
                .map { $0.lowercased() }
        )
        for index in importedLists.indices {
            let name = importedLists[index].name
            var candidate = name
            var suffix = 2
            while usedNames.contains(candidate.lowercased()) {
                candidate = "\(name) \(suffix)"
                suffix += 1
            }
            if candidate != name {
                importedLists[index].name = candidate
            }
            usedNames.insert(candidate.lowercased())
        }
        for index in importedSmartLists.indices {
            let name = importedSmartLists[index].name
            var candidate = name
            var suffix = 2
            while usedNames.contains(candidate.lowercased()) {
                candidate = "\(name) \(suffix)"
                suffix += 1
            }
            if candidate != name {
                importedSmartLists[index].name = candidate
            }
            usedNames.insert(candidate.lowercased())
        }

        let inserted = Database.shared.restoreBackup(
            items: items,
            lists: importedLists,
            smartLists: importedSmartLists,
            memberships: backup.memberships
        )
        return BackupImportSummary(
            newlyImportedItems: inserted,
            totalBackupItems: backup.items.count,
            listCount: importedLists.count + importedSmartLists.count
        )
    }
}
