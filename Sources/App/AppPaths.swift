import Foundation

/// Centralised file locations. `dataDirOverride` is used by the
/// `--data-dir` command line switch so the prototype can be tested with a
/// throw-away database.
enum AppPaths {
    static var dataDirOverride: URL?

    static let bundleIdentifier = "com.local.PasteClone"

    static var dataDir: URL {
        if let dataDirOverride { return dataDirOverride }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("PasteClone", isDirectory: true)
    }

    static var dbURL: URL {
        dataDir.appendingPathComponent("PasteClone.sqlite")
    }

    static var imagesDir: URL {
        dataDir.appendingPathComponent("Images", isDirectory: true)
    }

    static func ensureDirectories() {
        let fm = FileManager.default
        try? fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)
    }
}
