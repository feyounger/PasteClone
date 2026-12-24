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
                    VStack(alignment: .leading, spacing: 14) {
                        header(item)
                        Rectangle()
                            .fill(PasteTheme.hairline)
                            .frame(height: 1)
                        content(item)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: PasteTheme.previewCornerRadius, style: .continuous)
                .fill(PasteTheme.previewSurface)
        )
        .clipShape(RoundedRectangle(cornerRadius: PasteTheme.previewCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PasteTheme.previewCornerRadius, style: .continuous)
                .stroke(PasteTheme.hairline, lineWidth: 1)
        )
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(PasteTheme.blue.opacity(0.10))
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(PasteTheme.blue)
            }
            .frame(width: 56, height: 56)

            Text(emptyTitle)
                .font(.system(size: 14.5, weight: .semibold))
            Text(emptyHint)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(22)
        .multilineTextAlignment(.center)
    }

    private func header(_ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(PasteTheme.accent(for: item).opacity(0.16))
                    Image(systemName: item.symbolName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(PasteTheme.accent(for: item))
                }
                .frame(width: 29, height: 29)

                Text(Formatting.typeName(item))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.86))

                if item.isPinned {
                    headerBadge("置顶", symbol: "pin.fill")
                }
                if item.hasOCR {
                    headerBadge("OCR", symbol: nil)
                }

                Spacer(minLength: 6)

                if let source = item.sourceAppName, !source.isEmpty, !item.isSnippet {
                    Text(source)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                Text(verbatim: title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(2)
                    .lineSpacing(1)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Text(Formatting.exactDate(item.createdAt))
                if item.byteSize > 0 {
                    Text("·")
                    Text(Formatting.bytes(item.byteSize))
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
    }

    private func headerBadge(_ title: String, symbol: String?) -> some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 8.5, weight: .semibold))
            }
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
        }
        .foregroundStyle(.primary.opacity(0.62))
        .padding(.horizontal, 6)
        .frame(height: 19)
        .background(Capsule().fill(Color.primary.opacity(0.065)))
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
            Text(verbatim: preview.text.isEmpty ? "空内容" : preview.text)
                .font(.system(size: 13))
                .lineSpacing(3)
                .foregroundStyle(preview.text.isEmpty ? Color.secondary : Color.primary.opacity(0.88))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(PasteTheme.subtleSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(PasteTheme.hairline, lineWidth: 1)
                )
            if let note = preview.note {
                Text(verbatim: note)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if item.isSnippet {
            Text("支持占位符：{date}、{time}、{datetime}、{clipboard}；复制时自动替换。")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func colorView(hex: String) -> some View {
        HStack(spacing: 13) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: NSColor(hex: hex) ?? .gray))
                .frame(width: 126, height: 92)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: hex.uppercased())
                    .font(.system(size: 16, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                Text("复制的颜色值")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func imageContent(_ item: ClipboardItem) -> some View {
        if let path = item.imagePath, let image = NSImage(contentsOfFile: path) {
            VStack(alignment: .leading, spacing: 12) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                if let ocr = item.ocrText, !ocr.isEmpty {
                    let preview = self.previewText(ocr)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 5) {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 11, weight: .semibold))
                            Text("OCR 识别文字")
                                .font(.system(size: 11, weight: .semibold))
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(PasteTheme.blue)
                        }
                        .foregroundStyle(.secondary)

                        Text(verbatim: preview.text)
                            .font(.system(size: 11.5))
                            .lineSpacing(2)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let note = preview.note {
                            Text(verbatim: note)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(PasteTheme.subtleSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(PasteTheme.hairline, lineWidth: 1)
                    )
                }
            }
        } else {
            Text("图片文件不存在")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
        }
    }

    private func fileContent(_ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(item.filePaths.prefix(8)), id: \.self) { path in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                        .resizable()
                        .frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(URL(fileURLWithPath: path).lastPathComponent)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Text(path)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(PasteTheme.subtleSurface)
                )
            }
            if item.filePaths.count > 8 {
                Text("还有 \(item.filePaths.count - 8) 个文件")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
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
