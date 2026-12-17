import AppKit

enum Formatting {
    static func relativeDate(_ date: Date) -> String {
        if abs(date.timeIntervalSinceNow) < 5 { return "刚刚" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    static func exactDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func bytes(_ count: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
    }

    static func typeName(_ item: ClipboardItem) -> String {
        if item.isSnippet { return "片段" }
        if item.isColor { return "颜色" }
        switch item.type {
        case ClipType.link: return "链接"
        case ClipType.image: return "图片"
        case ClipType.file: return "文件"
        default: return "文本"
        }
    }

    static func listSubtitle(_ item: ClipboardItem) -> String {
        var parts: [String] = []
        if item.isSnippet {
            parts.append("片段")
        } else if item.isColor {
            parts.append("颜色")
        } else if let source = item.sourceAppName, !source.isEmpty {
            parts.append(source)
        }
        if item.hasOCR { parts.append("OCR") }
        if item.isPinned { parts.append("置顶") }
        parts.append(relativeDate(item.lastUsedAt))
        return parts.joined(separator: " · ")
    }
}

extension NSColor {
    convenience init?(hex string: String) {
        var hex = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        if hex.count == 3 {
            hex = hex.map { "\($0)\($0)" }.joined()
        }
        guard hex.count == 6 || hex.count == 8 else { return nil }
        var value: UInt64 = 0
        guard Scanner(string: hex).scanHexInt64(&value) else { return nil }
        let red, green, blue, alpha: UInt64
        if hex.count == 8 {
            red = (value >> 24) & 0xFF
            green = (value >> 16) & 0xFF
            blue = (value >> 8) & 0xFF
            alpha = value & 0xFF
        } else {
            red = (value >> 16) & 0xFF
            green = (value >> 8) & 0xFF
            blue = value & 0xFF
            alpha = 0xFF
        }
        self.init(
            srgbRed: CGFloat(red) / 255,
            green: CGFloat(green) / 255,
            blue: CGFloat(blue) / 255,
            alpha: CGFloat(alpha) / 255
        )
    }
}
