import Foundation
import CryptoKit

enum ClipType {
    static let text = "text"
    static let link = "link"
    static let image = "image"
    static let file = "file"
}

enum ItemFilter: String, CaseIterable {
    case all
    case text
    case link
    case image
    case file
    case snippet

    var title: String {
        switch self {
        case .all: return "全部"
        case .text: return "文本"
        case .link: return "链接"
        case .image: return "图片"
        case .file: return "文件"
        case .snippet: return "片段"
        }
    }
}

struct ClipboardItem: Identifiable, Equatable, Codable {
    let id: String
    var type: String
    var createdAt: Date
    var updatedAt: Date
    var lastUsedAt: Date
    var sourceAppBundle: String?
    var sourceAppName: String?
    var title: String?
    var plainText: String?
    var searchText: String
    var rtfData: Data?
    var htmlData: Data?
    var imagePath: String?
    var filePaths: [String]
    var ocrText: String?
    var colorHex: String?
    var isPinned: Bool
    var isSnippet: Bool
    var contentHash: String
    var byteSize: Int

    var isImage: Bool { type == ClipType.image }
    var isLink: Bool { type == ClipType.link }
    var isFile: Bool { type == ClipType.file }
    var isColor: Bool { colorHex != nil }
    var hasOCR: Bool { !(ocrText ?? "").isEmpty }

    var displayTitle: String {
        if isSnippet {
            let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "未命名片段" : t
        }
        if let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmedTitle.isEmpty {
            return trimmedTitle
        }
        if let colorHex {
            return "颜色 \(colorHex)"
        }
        if isLink {
            return plainText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "链接"
        }
        if isImage {
            return title?.isEmpty == false ? title! : "图片"
        }
        if isFile {
            return title?.isEmpty == false ? title! : "文件"
        }
        let text = (plainText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return title?.isEmpty == false ? title! : "空内容"
        }
        let collapsed = text
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return String(collapsed.prefix(120))
    }

    var symbolName: String {
        if isSnippet { return "text.badge.plus" }
        if isColor { return "circle.fill" }
        switch type {
        case ClipType.link: return "link"
        case ClipType.image: return "photo"
        case ClipType.file: return "doc"
        default: return "doc.text"
        }
    }

    static func makeText(
        _ text: String,
        type: String = ClipType.text,
        sourceBundle: String? = nil,
        sourceName: String? = nil,
        createdAt: Date = Date(),
        lastUsedAt: Date? = nil,
        title: String? = nil,
        isSnippet: Bool = false,
        isPinned: Bool = false,
        colorHex: String? = nil,
        rtfData: Data? = nil,
        htmlData: Data? = nil
    ) -> ClipboardItem {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = createdAt
        let searchText = [title ?? "", text].filter { !$0.isEmpty }.joined(separator: "\n")
        return ClipboardItem(
            id: UUID().uuidString,
            type: type,
            createdAt: now,
            updatedAt: now,
            lastUsedAt: lastUsedAt ?? now,
            sourceAppBundle: sourceBundle,
            sourceAppName: sourceName,
            title: title,
            plainText: text.isEmpty ? nil : text,
            searchText: searchText,
            rtfData: rtfData,
            htmlData: htmlData,
            imagePath: nil,
            filePaths: [],
            ocrText: nil,
            colorHex: colorHex,
            isPinned: isPinned,
            isSnippet: isSnippet,
            contentHash: ContentHashing.sha256(
                strings: ["text", trimmed, title ?? ""],
                datas: [rtfData, htmlData].compactMap { $0 }
            ),
            byteSize: text.utf8.count
        )
    }
}

enum ContentHashing {
    static func sha256(strings: [String], datas: [Data] = []) -> String {
        var hasher = SHA256()
        for string in strings {
            hasher.update(data: Data(string.utf8))
            hasher.update(data: Data([0x1F]))
        }
        for data in datas {
            hasher.update(data: data)
            hasher.update(data: Data([0x1E]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
