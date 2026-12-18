import SwiftUI
import AppKit

struct ItemPreviewView: View {
    let item: ClipboardItem?
    var emptyTitle: String = "没有可预览的内容"
    var emptyHint: String = "复制一些内容，再按 ⌘⇧V"
    private static let previewCharacterLimit = 2500
    private static let previewLineLimit = 45

    var body: some View {
        Group {
            if let item {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header(item)
                        Divider()
                        content(item)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                emptyState
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.thinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text(emptyTitle)
                .font(.system(size: 13, weight: .medium))
            Text(emptyHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func header(_ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(iconColor(item))
                    .frame(width: 18)
                Text(Formatting.typeName(item))
                    .font(.system(size: 12, weight: .semibold))
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
                Spacer()
                if let source = item.sourceAppName, !source.isEmpty, !item.isSnippet {
                    Text(source)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            if let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
            HStack(spacing: 6) {
                Text(Formatting.exactDate(item.createdAt))
                if item.byteSize > 0 {
                    Text("·")
                    Text(Formatting.bytes(item.byteSize))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func content(_ item: ClipboardItem) -> some View {
        if item.isColor, let hex = item.colorHex {
            colorView(hex: hex)
        } else if item.isImage {
            imageContent(item)
        } else if item.isFile {
            fileContent(item)
        } else {
            let preview = self.previewText(item.plainText ?? "")
            Text(verbatim: preview.text)
                .font(.system(size: 13))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let note = preview.note {
                Text(verbatim: note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if item.isSnippet {
            Text("支持占位符：{date}、{time}、{datetime}、{clipboard}；复制时自动替换。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
    }

    private func iconColor(_ item: ClipboardItem) -> Color {
        if item.isColor, let hex = item.colorHex, let color = NSColor(hex: hex) {
            return Color(nsColor: color)
        }
        if item.isSnippet { return .accentColor }
        return .secondary
    }

    private func colorView(hex: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: NSColor(hex: hex) ?? .gray))
                .frame(width: 120, height: 84)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: hex)
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                Text("复制的颜色值")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func imageContent(_ item: ClipboardItem) -> some View {
        if let path = item.imagePath, let image = NSImage(contentsOfFile: path) {
            VStack(alignment: .leading, spacing: 10) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .cornerRadius(6)
                if let ocr = item.ocrText, !ocr.isEmpty {
                    let preview = self.previewText(ocr)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("OCR 识别文字")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(verbatim: preview.text)
                            .font(.system(size: 12))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let note = preview.note {
                            Text(verbatim: note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.primary.opacity(0.04))
                    )
                }
            }
        } else {
            Text("图片文件不存在")
                .foregroundStyle(.secondary)
        }
    }

    private func fileContent(_ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(item.filePaths.prefix(8)), id: \.self) { path in
                HStack(spacing: 8) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Text(path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            if item.filePaths.count > 8 {
                Text("还有 \(item.filePaths.count - 8) 个文件")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Large clipboard entries (code files, logs, OCR blocks) are far too
    /// expensive to layout in full on every hover. Preview only the opening
    /// portion; the actual copy/edit operations still use the complete text.
    private func previewText(_ text: String) -> (text: String, note: String?) {
        let totalCharacters = text.count
        var shown = text
        var cutByCharacters = false
        if totalCharacters > Self.previewCharacterLimit {
            let end = text.index(text.startIndex, offsetBy: Self.previewCharacterLimit)
            shown = String(text[..<end])
            cutByCharacters = true
        }

        var totalLines = 1
        for character in text where character == "\n" {
            totalLines += 1
        }
        var lines = shown.components(separatedBy: "\n")
        var cutByLines = false
        if lines.count > Self.previewLineLimit {
            lines = Array(lines.prefix(Self.previewLineLimit))
            shown = lines.joined(separator: "\n")
            cutByLines = true
        }

        guard cutByCharacters || cutByLines else { return (shown, nil) }
        var cuts: [String] = []
        if cutByCharacters {
            cuts.append("前 \(NumberFormatter.localizedString(from: NSNumber(value: Self.previewCharacterLimit), number: .decimal)) 个字符")
        }
        if cutByLines {
            cuts.append("前 \(Self.previewLineLimit) 行")
        }
        let characterCount = NumberFormatter.localizedString(from: NSNumber(value: totalCharacters), number: .decimal)
        let lineCount = NumberFormatter.localizedString(from: NSNumber(value: totalLines), number: .decimal)
        let note = "仅预览\(cuts.joined(separator: "、"))（原文共 \(characterCount) 个字符 / \(lineCount) 行）；复制时仍是完整内容。"
        return (shown, note)
    }
}
