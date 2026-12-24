import SwiftUI
import AppKit

enum ClipboardDragType {
    static let itemID = "com.local.PasteClone.item-id"
}

final class ClipboardRailModel: ObservableObject {
    @Published var items: [ClipboardItem] = []
    @Published var selectedIDs: Set<String> = []
    @Published var primaryID: String?
    @Published var anchorID: String?
    @Published var isCompact = false
    @Published var activeCustomListID: String?
    @Published var scrollRequest = UUID()
    @Published var revealGeneration = 0

    func requestScroll() {
        scrollRequest = UUID()
    }

    /// Bump to re-run the staggered card entrance on the next panel reveal.
    func requestReveal() {
        revealGeneration += 1
    }
}

enum ClipboardRailCommand {
    case select(String, toggle: Bool, extend: Bool, selectionOnly: Bool)
    case hover(String, Bool)
    case paste(ClipboardItem)
    case pastePlainText(ClipboardItem)
    case copy(ClipboardItem)
    case togglePin(ClipboardItem)
    case delete(ClipboardItem)
    case editSnippet(ClipboardItem)
    case toggleList(ClipboardItem, String)
    case manageLists
    case pasteTo(ClipboardItem, NSRunningApplication)
    case moveInList(ClipboardItem, Bool)
    case addToPasteStack(ClipboardItem)
    case open(ClipboardItem)
    case dragStarted(ClipboardItem)
    case textTransform(ClipboardItem, TextTransformation)
}

struct ClipboardRailView: View {
    @ObservedObject var model: ClipboardRailModel
    let onCommand: (ClipboardRailCommand) -> Void

    var body: some View {
        ZStack {
            if model.items.isEmpty {
                emptyState
            } else {
                GeometryReader { geometry in
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .center, spacing: 14) {
                                ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                                    ClipboardCardView(
                                        item: item,
                                        index: index,
                                        isSelected: model.selectedIDs.contains(item.id),
                                        isCompact: model.isCompact,
                                        canReorderInList: model.activeCustomListID != nil,
                                        onCommand: onCommand
                                    )
                                    .id("\(item.id)-\(model.revealGeneration)")
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 12)
                            .frame(minWidth: geometry.size.width, alignment: .center)
                        }
                    .onChange(of: model.scrollRequest) { _, _ in
                        guard let id = model.primaryID else { return }
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var emptyState: some View {
        VStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(PasteTheme.blue.opacity(0.11))
                Image(systemName: "rectangle.stack.badge.plus")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(PasteTheme.blue)
            }
            .frame(width: 54, height: 54)

            Text("还没有复制内容")
                .font(.system(size: 14, weight: .semibold))
            Text("复制任意文字或图片，再按 ⌘⇧V 呼出")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}

private struct ClipboardCardView: View {
    let item: ClipboardItem
    let index: Int
    let isSelected: Bool
    let isCompact: Bool
    let canReorderInList: Bool
    let onCommand: (ClipboardRailCommand) -> Void
    @State private var isHovering = false
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 7 : 9) {
            HStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.16))
                    Image(systemName: item.symbolName)
                        .font(.system(size: isCompact ? 9 : 10, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: isCompact ? 22 : 24, height: isCompact ? 22 : 24)

                Text(Formatting.typeName(item))
                    .font(.system(size: isCompact ? 10.5 : 11, weight: .semibold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(accent)
                }

                Spacer(minLength: 2)

                Text(verbatim: Formatting.relativeDate(item.lastUsedAt))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.60))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }

            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()

            HStack(spacing: 5) {
                if item.isSnippet {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.5))
                } else if let icon = sourceAppIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 13, height: 13)
                        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                } else {
                    Image(systemName: "clipboard")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.45))
                }
                Text(verbatim: item.sourceAppName ?? (item.isSnippet ? "片段" : "剪贴板"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.64))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let size = sizeDetail {
                    Text(verbatim: size)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.5))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                if index < 9 {
                    Text("⌘\(index + 1)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary.opacity(0.66))
                        .padding(.horizontal, 5)
                        .frame(height: 17)
                        .background(Capsule().fill(Color.primary.opacity(0.065)))
                        .help("⌘\(index + 1) 快速粘贴")
                }
            }
        }
        .padding(isCompact ? 10 : 13)
        .frame(width: isCompact ? 184 : 224, height: isCompact ? 178 : 250, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: PasteTheme.cardCornerRadius, style: .continuous)
                .fill(PasteTheme.cardSurface(for: item))
                .overlay(
                    RoundedRectangle(cornerRadius: PasteTheme.cardCornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accent.opacity(isSelected ? 0.12 : 0.075),
                                    accent.opacity(0.004)
                                ],
                                startPoint: .topTrailing,
                                endPoint: .bottomLeading
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: PasteTheme.cardCornerRadius, style: .continuous)
                .stroke(
                    isSelected ? PasteTheme.blueBright : Color.primary.opacity(isHovering ? 0.15 : 0.065),
                    lineWidth: isSelected ? 2 : (isHovering ? 1.4 : 1)
                )
        )
        .shadow(
            color: .black.opacity(isSelected ? 0.17 : (isHovering ? 0.11 : 0.055)),
            radius: isSelected ? 11 : (isHovering ? 10 : 6),
            x: 0,
            y: isSelected ? 5 : (isHovering ? 4 : 2)
        )
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 14)
        .scaleEffect(isSelected ? 1.016 : (isHovering ? 1.006 : 1.0))
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: isSelected)
        .animation(.spring(response: 0.22, dampingFraction: 0.85), value: isHovering)
        .zIndex(isSelected ? 1 : 0)
        .contentShape(RoundedRectangle(cornerRadius: PasteTheme.cardCornerRadius, style: .continuous))
        .onTapGesture(count: 1) {
            let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
            onCommand(.select(
                item.id,
                toggle: flags.contains(.command),
                extend: flags.contains(.shift),
                selectionOnly: flags.contains(.option)
            ))
        }
        .onHover { hovering in
            isHovering = hovering
            onCommand(.hover(item.id, hovering))
        }
        .contextMenu {
            contextMenuItems
        }
        .onDrag {
            onCommand(.dragStarted(item))
            return dragProvider()
        }
        .onAppear {
            guard !shown else { return }
            let stagger = Double(min(index, 8)) * 0.028
            withAnimation(.spring(response: 0.44, dampingFraction: 0.88).delay(stagger)) {
                shown = true
            }
        }
        .help(item.displayTitle)
    }

    @ViewBuilder
    private var preview: some View {
        if item.isColor, let hex = item.colorHex {
            VStack(alignment: .leading, spacing: 7) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: NSColor(hex: hex) ?? .gray))
                    .frame(height: isCompact ? 72 : 148)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
                Text(verbatim: hex)
                    .font(.system(size: isCompact ? 11.5 : 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary.opacity(0.86))
                    .lineLimit(1)
            }
        } else if item.isImage {
            if let path = item.imagePath, let image = NSImage(contentsOfFile: path) {
                // Fill the thumbnail box without letting very wide/tall images
                // report a huge intrinsic size back to the card. Both axes need
                // an explicit frame; clipping only the height is not enough.
                let thumbnailWidth: CGFloat = isCompact ? 158 : 198
                let thumbnailHeight: CGFloat = isCompact ? 92 : 150
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: thumbnailWidth, height: thumbnailHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.primary.opacity(0.07), lineWidth: 1)
                    )
            } else {
                placeholder("photo")
            }
        } else if item.isSnippet {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: item.title ?? "未命名片段")
                    .font(.system(size: isCompact ? 12 : 13.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.90))
                    .lineSpacing(1)
                    .lineLimit(isCompact ? 1 : 2)
                Text(verbatim: item.plainText ?? "")
                    .font(.system(size: isCompact ? 10.5 : 11.5))
                    .foregroundStyle(.primary.opacity(0.64))
                    .lineSpacing(2)
                    .lineLimit(isCompact ? 4 : 6)
            }
        } else if item.isFile {
            VStack(alignment: .leading, spacing: 8) {
                if let first = item.filePaths.first, FileManager.default.fileExists(atPath: first) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                        .resizable()
                        .frame(width: isCompact ? 28 : 38, height: isCompact ? 28 : 38)
                        .shadow(color: .black.opacity(0.10), radius: 5, y: 2)
                } else {
                    Image(systemName: "doc")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: item.title ?? "文件")
                    .font(.system(size: isCompact ? 11.5 : 12.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineSpacing(1)
                    .lineLimit(isCompact ? 1 : 2)
                if item.filePaths.count > 1 {
                    Text("等 \(item.filePaths.count) 个文件")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.primary.opacity(0.64))
                }
            }
        } else if item.isLink {
            linkPreview
        } else {
            Text(verbatim: item.plainText ?? item.title ?? "")
                .font(.system(size: isCompact ? 11 : 12))
                .lineSpacing(isCompact ? 1.8 : 3)
                .foregroundStyle(.primary.opacity(0.88))
                .lineLimit(isCompact ? 5 : 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var linkPreview: some View {
        let raw = (item.plainText ?? item.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(string: raw)
        let host = (url?.host ?? raw)
            .replacingOccurrences(of: "www.", with: "")
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
        let path = url?.path ?? ""
        let displayPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accent.opacity(0.16))
                    Image(systemName: "globe")
                        .font(.system(size: isCompact ? 12 : 14, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: isCompact ? 28 : 34, height: isCompact ? 28 : 34)

                Text(verbatim: host.isEmpty ? "链接" : host)
                    .font(.system(size: isCompact ? 12 : 13.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(2)
            }

            if !isCompact, !displayPath.isEmpty {
                Text(verbatim: "/" + displayPath)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.primary.opacity(0.64))
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Text("打开链接")
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.primary.opacity(0.72))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func placeholder(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 28))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var accent: Color {
        PasteTheme.accent(for: item)
    }

    /// Compact size / character count shown in the card footer, mirroring the
    /// "1.72 MB" / "954 个字符" details in iCopy's horizontal rail.
    private var sizeDetail: String? {
        if item.isFile || item.isImage {
            guard item.byteSize > 0 else { return nil }
            return Formatting.bytes(item.byteSize)
        }
        if let text = item.plainText, !text.isEmpty {
            let count = text.count
            return "\(count) 字符"
        }
        return nil
    }

    private var sourceAppIcon: NSImage? {
        guard let bundle = item.sourceAppBundle,
              !bundle.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private var hasPlainText: Bool {
        !(item.plainText ?? "").isEmpty || item.hasOCR
    }

    private var canOpenItem: Bool {
        item.isLink || item.isFile || (item.isImage && item.imagePath != nil)
    }

    @ViewBuilder
    private var contextMenuItems: some View {
        let lists = Database.shared.fetchLists()
        let memberships = Database.shared.itemListMemberships(itemID: item.id)
        let apps = otherRunningApps()

        if canReorderInList {
            Button("在列表中上移") {
                onCommand(.moveInList(item, true))
            }
            Button("在列表中下移") {
                onCommand(.moveInList(item, false))
            }
            Divider()
        }

        Button("粘贴") {
            onCommand(.paste(item))
        }

        if hasPlainText {
            Button("以纯文本粘贴") {
                onCommand(.pastePlainText(item))
            }
        }

        Button("复制") {
            onCommand(.copy(item))
        }

        if let source = item.transformSourceText {
            let choices = TextTransformation.available(for: source)
            if !choices.isEmpty {
                Menu("快速处理") {
                    ForEach(choices) { transform in
                        Button(transform.title) {
                            onCommand(.textTransform(item, transform))
                        }
                    }
                }
            }
        }

        if canOpenItem {
            Button("打开") {
                onCommand(.open(item))
            }
        }

        if !apps.isEmpty {
            Menu("粘贴到") {
                ForEach(apps, id: \.processIdentifier) { app in
                    Button(app.localizedName ?? app.bundleIdentifier ?? "应用") {
                        onCommand(.pasteTo(item, app))
                    }
                }
            }
        }

        Menu("添加到列表") {
            ForEach(lists) { list in
                Button {
                    onCommand(.toggleList(item, list.id))
                } label: {
                    HStack {
                        if memberships.contains(list.id) {
                            Image(systemName: "checkmark")
                        }
                        Text(list.name)
                    }
                }
            }
            if !lists.isEmpty {
                Divider()
            }
            Button("管理列表…") {
                onCommand(.manageLists)
            }
        }

        Button(item.isPinned ? "取消置顶" : "置顶") {
            onCommand(.togglePin(item))
        }

        if item.isSnippet {
            Button("编辑片段…") {
                onCommand(.editSnippet(item))
            }
        }

        Button("加入粘贴栈") {
            onCommand(.addToPasteStack(item))
        }

        Divider()

        Button("删除", role: .destructive) {
            onCommand(.delete(item))
        }
    }

    private func otherRunningApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter {
                $0.activationPolicy == .regular
                    && !$0.isTerminated
                    && $0.bundleIdentifier != AppPaths.bundleIdentifier
            }
            .sorted {
                ($0.localizedName ?? "").localizedCaseInsensitiveCompare($1.localizedName ?? "") == .orderedAscending
            }
    }

    private func dragProvider() -> NSItemProvider {
        var provider: NSItemProvider?
        if item.isSnippet {
            let resolved = SnippetResolver.resolve(item.plainText ?? "")
            provider = NSItemProvider(object: resolved as NSString)
        }
        if provider == nil, item.isFile,
           let first = item.filePaths.first,
           FileManager.default.fileExists(atPath: first),
           let fileProvider = NSItemProvider(contentsOf: URL(fileURLWithPath: first)) {
            provider = fileProvider
        }
        if provider == nil, item.isImage,
           let path = item.imagePath,
           let image = NSImage(contentsOfFile: path) {
            provider = NSItemProvider(object: image)
        }
        if provider == nil, let text = item.plainText {
            provider = NSItemProvider(object: text as NSString)
        }
        let result = provider ?? NSItemProvider()
        result.registerDataRepresentation(
            forTypeIdentifier: ClipboardDragType.itemID,
            visibility: .all
        ) { [id = item.id] completion in
            completion(Data(id.utf8), nil)
            return nil
        }
        return result
    }
}
