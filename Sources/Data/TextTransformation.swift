import Foundation

/// Pure, local text transformations available from the item context menu.
/// `nil` means the transformation is not applicable to the given text.
enum TextTransformation: String, CaseIterable, Identifiable {
    case trim
    case collapseBlankLines
    case sortLines
    case uniqueLines
    case uppercase
    case lowercase
    case prettyJSON
    case minifyJSON
    case stripTracking
    case markdownLink
    case base64Encode
    case base64Decode

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trim: return "清理首尾空白"
        case .collapseBlankLines: return "合并连续空行"
        case .sortLines: return "按行排序"
        case .uniqueLines: return "行去重"
        case .uppercase: return "转为大写"
        case .lowercase: return "转为小写"
        case .prettyJSON: return "JSON 格式化"
        case .minifyJSON: return "JSON 压缩"
        case .stripTracking: return "移除 URL 跟踪参数"
        case .markdownLink: return "转为 Markdown 链接"
        case .base64Encode: return "Base64 编码"
        case .base64Decode: return "Base64 解码"
        }
    }

    func apply(to text: String) -> String? {
        guard !text.isEmpty else { return nil }
        switch self {
        case .trim:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .collapseBlankLines:
            return collapseBlankLines(text)
        case .sortLines:
            let lines = normalizedLines(text).filter { !$0.isEmpty }
            guard !lines.isEmpty else { return nil }
            return lines.sorted {
                $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
            }.joined(separator: "\n")
        case .uniqueLines:
            var seen = Set<String>()
            let lines = normalizedLines(text).filter { !$0.isEmpty }
            guard !lines.isEmpty else { return nil }
            return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
        case .uppercase:
            return text.uppercased()
        case .lowercase:
            return text.lowercased()
        case .prettyJSON:
            return formattedJSON(text, pretty: true)
        case .minifyJSON:
            return formattedJSON(text, pretty: false)
        case .stripTracking:
            return removingTrackingParameters(text)
        case .markdownLink:
            return markdownLink(text)
        case .base64Encode:
            return Data(text.utf8).base64EncodedString()
        case .base64Decode:
            return decodedBase64(text)
        }
    }

    static func available(for text: String) -> [TextTransformation] {
        allCases.filter { $0.apply(to: text) != nil }
    }

    // MARK: - Line helpers

    private func normalizedLines(_ text: String) -> [String] {
        Self.normalizeNewlines(text).components(separatedBy: "\n")
    }

    private static func normalizeNewlines(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private func collapseBlankLines(_ text: String) -> String {
        let lines = normalizedLines(text)
        var output: [String] = []
        var previousWasBlank = false
        for line in lines {
            let isBlank = line.trimmingCharacters(in: .whitespaces).isEmpty
            if isBlank {
                if previousWasBlank { continue }
                output.append("")
            } else {
                output.append(line)
            }
            previousWasBlank = isBlank
        }
        return output.joined(separator: "\n")
    }

    // MARK: - JSON

    private func formattedJSON(_ text: String, pretty: Bool) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              JSONSerialization.isValidJSONObject(object) else { return nil }
        var options: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
        if pretty { options.insert(.prettyPrinted) }
        guard let encoded = try? JSONSerialization.data(withJSONObject: object, options: options),
              let result = String(data: encoded, encoding: .utf8) else { return nil }
        return result
    }

    // MARK: - URL helpers

    private static let trackingParameterNames: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "twclid",
        "igshid", "mc_cid", "mc_eid", "yclid", "mkt_tok", "rb_clickid",
        "srsltid", "gad_source", "gad_campaignid", "_hsenc", "_hsmi",
        "_openstat", "s_cid", "vero_id"
    ]

    private func removingTrackingParameters(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isNewline),
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              let queryItems = components.queryItems, !queryItems.isEmpty else { return nil }
        let filtered = queryItems.filter { !isTrackingParameter($0.name) }
        guard filtered.count != queryItems.count else { return nil }
        var updated = components
        updated.queryItems = filtered.isEmpty ? nil : filtered
        return updated.url?.absoluteString
    }

    private func isTrackingParameter(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.hasPrefix("utm_") || Self.trackingParameterNames.contains(lower)
    }

    private func markdownLink(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isNewline),
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else { return nil }
        var label = host.lowercased()
        if label.hasPrefix("www.") { label.removeFirst(4) }
        let path = components.path
        if !path.isEmpty, path != "/" {
            label += path
        }
        label = label
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        let needsAngleBrackets = trimmed.contains(where: { $0 == " " || $0 == "(" || $0 == ")" })
        let destination = needsAngleBrackets ? "<\(trimmed)>" : trimmed
        return "[\(label)](\(destination))"
    }

    // MARK: - Base64

    private func decodedBase64(_ text: String) -> String? {
        var cleaned = text.filter { !$0.isWhitespace }
        cleaned = cleaned
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        guard !cleaned.isEmpty, cleaned.count % 4 != 1 else { return nil }
        if cleaned.count % 4 != 0 {
            cleaned += String(repeating: "=", count: 4 - cleaned.count % 4)
        }
        guard let data = Data(base64Encoded: cleaned),
              let decoded = String(data: data, encoding: .utf8),
              !decoded.isEmpty else { return nil }
        return decoded
    }
}

extension ClipboardItem {
    /// Plain text when there is one; otherwise OCR text for image items.
    var transformSourceText: String? {
        if let plainText, !plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plainText
        }
        if let ocrText, !ocrText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ocrText
        }
        return nil
    }
}
