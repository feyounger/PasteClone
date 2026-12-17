import AppKit

enum SnippetResolver {
    static func resolve(_ content: String, now: Date = Date()) -> String {
        guard content.contains("{") else { return content }
        let clipboard = NSPasteboard.general.string(forType: .string) ?? ""

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale.current
        dateFormatter.dateFormat = "yyyy-MM-dd"

        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale.current
        timeFormatter.dateFormat = "HH:mm"

        let dateTimeFormatter = DateFormatter()
        dateTimeFormatter.locale = Locale.current
        dateTimeFormatter.dateFormat = "yyyy-MM-dd HH:mm"

        var result = content
        result = result.replacingOccurrences(of: "{date}", with: dateFormatter.string(from: now))
        result = result.replacingOccurrences(of: "{time}", with: timeFormatter.string(from: now))
        result = result.replacingOccurrences(of: "{datetime}", with: dateTimeFormatter.string(from: now))
        result = result.replacingOccurrences(of: "{clipboard}", with: clipboard)
        return result
    }
}

enum PasteboardWriter {
    static func write(item: ClipboardItem) {
        _ = write(items: [item])
    }

    /// Writes single or multiple items. Multiple text-like items are joined
    /// with newlines; multiple files/images are written as a batch.
    @discardableResult
    static func write(items: [ClipboardItem]) -> Bool {
        guard !items.isEmpty else { return false }
        if items.count == 1 {
            return writeSingle(items[0])
        }

        let pasteboard = NSPasteboard.general

        if items.allSatisfy({ $0.isFile }) {
            let urls = items.flatMap { $0.filePaths }.map { URL(fileURLWithPath: $0) as NSURL }
            guard !urls.isEmpty else { return false }
            pasteboard.clearContents()
            pasteboard.writeObjects(urls)
            ClipboardMonitor.shared.markCurrentChangeCount()
            return true
        }

        if items.allSatisfy({ $0.isImage }) {
            let images = items.compactMap { item -> NSImage? in
                guard let path = item.imagePath else { return nil }
                return NSImage(contentsOfFile: path)
            }
            guard !images.isEmpty else { return false }
            pasteboard.clearContents()
            pasteboard.writeObjects(images)
            ClipboardMonitor.shared.markCurrentChangeCount()
            return true
        }

        let texts = items.compactMap { textRepresentation(for: $0) }
        guard !texts.isEmpty else { return false }
        pasteboard.clearContents()
        pasteboard.setString(texts.joined(separator: "\n"), forType: .string)
        ClipboardMonitor.shared.markCurrentChangeCount()
        return true
    }

    private static func writeSingle(_ item: ClipboardItem) -> Bool {
        let pasteboard = NSPasteboard.general

        if item.isSnippet {
            let resolved = SnippetResolver.resolve(item.plainText ?? "")
            pasteboard.clearContents()
            pasteboard.setString(resolved, forType: .string)
            ClipboardMonitor.shared.markCurrentChangeCount()
            return true
        }

        if item.isImage {
            if let path = item.imagePath, let image = NSImage(contentsOfFile: path) {
                pasteboard.clearContents()
                pasteboard.writeObjects([image])
                ClipboardMonitor.shared.markCurrentChangeCount()
                return true
            }
            let fallback = item.plainText ?? item.title ?? "图片"
            pasteboard.clearContents()
            pasteboard.setString(fallback, forType: .string)
            ClipboardMonitor.shared.markCurrentChangeCount()
            return true
        }

        if item.isFile, !item.filePaths.isEmpty {
            let urls = item.filePaths.map { URL(fileURLWithPath: $0) as NSURL }
            pasteboard.clearContents()
            pasteboard.writeObjects(urls)
            ClipboardMonitor.shared.markCurrentChangeCount()
            return true
        }

        let hasText = item.plainText != nil || item.rtfData != nil || item.htmlData != nil
        guard hasText else { return false }
        pasteboard.clearContents()
        if let rtf = item.rtfData {
            pasteboard.setData(rtf, forType: .rtf)
        }
        if let html = item.htmlData {
            pasteboard.setData(html, forType: .html)
        }
        if let text = item.plainText {
            pasteboard.setString(text, forType: .string)
        }
        ClipboardMonitor.shared.markCurrentChangeCount()
        return true
    }

    /// Writes only a plain-text representation (snippet placeholders resolved,
    /// OCR text for images). Returns false when no selected item has text.
    @discardableResult
    static func writePlainText(item: ClipboardItem) -> Bool {
        writePlainText(items: [item])
    }

    @discardableResult
    static func writePlainText(items: [ClipboardItem]) -> Bool {
        let texts = items.compactMap { textRepresentation(for: $0) }
        guard !texts.isEmpty else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(texts.joined(separator: "\n"), forType: .string)
        ClipboardMonitor.shared.markCurrentChangeCount()
        return true
    }

    private static func textRepresentation(for item: ClipboardItem) -> String? {
        if item.isSnippet {
            let resolved = SnippetResolver.resolve(item.plainText ?? "")
            return resolved.isEmpty ? nil : resolved
        }
        if item.isImage {
            let ocr = item.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (ocr?.isEmpty == false) ? ocr : nil
        }
        if let text = item.plainText, !text.isEmpty {
            return text
        }
        if let title = item.title, !title.isEmpty {
            return title
        }
        return nil
    }
}
