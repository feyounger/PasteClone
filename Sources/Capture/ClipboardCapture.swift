import Foundation
import ImageIO

struct PasteboardSnapshot {
    let string: String?
    let rtfData: Data?
    let htmlData: Data?
    let imageData: Data?
    let fileURLs: [URL]
    let sourceBundle: String?
    let sourceName: String?
}

/// Turns a raw pasteboard snapshot into a peristed item. Work happens on a
/// background queue so large images and rich text never block the main thread.
final class ClipboardCapture {
    static let shared = ClipboardCapture()

    private let queue = DispatchQueue(label: "com.local.PasteClone.capture", qos: .userInitiated)

    func process(_ snapshot: PasteboardSnapshot) {
        queue.async { self.processLocked(snapshot) }
    }

    private func processLocked(_ snapshot: PasteboardSnapshot) {
        let now = Date()

        // 1. Files take precedence over any text fallback the pasteboard
        //    may also contain.
        if !snapshot.fileURLs.isEmpty {
            captureFiles(snapshot, at: now)
            return
        }

        // 2. Images.
        if let imageData = snapshot.imageData {
            captureImage(imageData, snapshot: snapshot, at: now)
            return
        }

        // 3. Text / rich text / links / colors.
        guard let rawText = snapshot.string, !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        captureText(rawText, snapshot: snapshot, at: now)
    }

    private func captureText(_ text: String, snapshot: PasteboardSnapshot, at now: Date) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let colorHex = Self.colorHex(from: trimmed)
        let isLink = colorHex == nil && Self.isLink(trimmed)
        let type = isLink ? ClipType.link : ClipType.text

        let hash = ContentHashing.sha256(
            strings: [type, trimmed, colorHex ?? ""],
            datas: [snapshot.rtfData, snapshot.htmlData].compactMap { $0 }
        )
        if let existing = Database.shared.itemByHash(hash) {
            Database.shared.updateDuplicate(
                id: existing.id,
                sourceBundle: snapshot.sourceBundle,
                sourceName: snapshot.sourceName
            )
            return
        }

        var item = ClipboardItem.makeText(
            text,
            type: type,
            sourceBundle: snapshot.sourceBundle,
            sourceName: snapshot.sourceName,
            createdAt: now,
            colorHex: colorHex,
            rtfData: snapshot.rtfData,
            htmlData: snapshot.htmlData
        )
        item.contentHash = hash
        let dataSize = text.utf8.count + (snapshot.rtfData?.count ?? 0) + (snapshot.htmlData?.count ?? 0)
        item.byteSize = dataSize
        Database.shared.insertItem(item)
    }

    private func captureImage(_ imageData: Data, snapshot: PasteboardSnapshot, at now: Date) {
        guard let converted = Self.pngData(from: imageData) else { return }
        let hash = ContentHashing.sha256(strings: ["image"], datas: [converted.data])
        if let existing = Database.shared.itemByHash(hash) {
            Database.shared.updateDuplicate(
                id: existing.id,
                sourceBundle: snapshot.sourceBundle,
                sourceName: snapshot.sourceName
            )
            return
        }

        let id = UUID().uuidString
        let filename = "\(id).png"
        let url = AppPaths.imagesDir.appendingPathComponent(filename, isDirectory: false)
        do {
            try converted.data.write(to: url, options: .atomic)
        } catch {
            fputs("[PasteClone][capture] image write failed: \(error.localizedDescription)\n", stderr)
            return
        }

        let title = "图像 \(converted.width) × \(converted.height)"
        let item = ClipboardItem(
            id: id,
            type: ClipType.image,
            createdAt: now,
            updatedAt: now,
            lastUsedAt: now,
            sourceAppBundle: snapshot.sourceBundle,
            sourceAppName: snapshot.sourceName,
            title: title,
            plainText: nil,
            searchText: title,
            rtfData: nil,
            htmlData: nil,
            imagePath: url.path,
            filePaths: [],
            ocrText: nil,
            colorHex: nil,
            isPinned: false,
            isSnippet: false,
            contentHash: hash,
            byteSize: converted.data.count
        )
        Database.shared.insertItem(item)
        OCRService.shared.recognizeAndUpdate(itemID: id, imagePath: url.path)
    }

    private func captureFiles(_ snapshot: PasteboardSnapshot, at now: Date) {
        let paths = snapshot.fileURLs.map { $0.standardizedFileURL.path }
        guard !paths.isEmpty else { return }

        let hash = ContentHashing.sha256(strings: ["file"] + paths)
        if let existing = Database.shared.itemByHash(hash) {
            Database.shared.updateDuplicate(
                id: existing.id,
                sourceBundle: snapshot.sourceBundle,
                sourceName: snapshot.sourceName
            )
            return
        }

        let names = paths.map { URL(fileURLWithPath: $0).lastPathComponent }
        let title: String
        if names.count == 1 {
            title = names[0]
        } else {
            title = "\(names[0]) 等 \(names.count) 个文件"
        }
        let searchText = (names + paths).joined(separator: "\n")
        let item = ClipboardItem(
            id: UUID().uuidString,
            type: ClipType.file,
            createdAt: now,
            updatedAt: now,
            lastUsedAt: now,
            sourceAppBundle: snapshot.sourceBundle,
            sourceAppName: snapshot.sourceName,
            title: title,
            plainText: paths.joined(separator: "\n"),
            searchText: searchText,
            rtfData: nil,
            htmlData: nil,
            imagePath: nil,
            filePaths: paths,
            ocrText: nil,
            colorHex: nil,
            isPinned: false,
            isSnippet: false,
            contentHash: hash,
            byteSize: 0
        )
        Database.shared.insertItem(item)
    }

    // MARK: - Helpers

    private static func pngData(from data: Data) -> (data: Data, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let mutableData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            mutableData,
            "public.png" as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return (mutableData as Data, cgImage.width, cgImage.height)
    }

    private static func isLink(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return false }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    private static func colorHex(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return nil }
        let hex = String(trimmed.dropFirst())
        guard hex.count == 3 || hex.count == 6 || hex.count == 8 else { return nil }
        let allowed = Set("0123456789abcdefABCDEF")
        guard hex.allSatisfy({ allowed.contains($0) }) else { return nil }
        if hex.count == 3 {
            let expanded = hex.map { "\($0)\($0)" }.joined()
            return "#" + expanded.uppercased()
        }
        return "#" + hex.uppercased()
    }
}
