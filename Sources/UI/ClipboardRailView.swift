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

    func requestScroll() {
        scrollRequest = UUID()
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
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 12) {
                            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                                ClipboardCardView(
                                    item: item,
                                    index: index,
                                    isSelected: model.selectedIDs.contains(item.id),
                                    isCompact: model.isCompact,
                                    canReorderInList: model.activeCustomListID != nil,
                                    onCommand: onCommand
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                    .onChange(of: model.scrollRequest) { _, _ in
                        guard let id = model.primaryID else { return }
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.26))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "rectangle.stack")
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            Text("这里还没有条目")
                .font(.system(size: 12, weight: .medium))
            Text("复制一些内容，再按 ⌘⇧V")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(isSelected ? 0.24 : 0.12))
                    Image(systemName: item.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: 22, height: 22)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }

                Spacer(minLength: 2)

                if index < 9 {
                    Text("\(index + 1)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                        .help("⌘\(index + 1) 快速粘贴")
                }

                if item.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.orange)
                }
            }

            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            HStack(spacing: 4) {
                if item.isSnippet {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                } else if let icon = sourceAppIcon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 12, height: 12)
                }
                Text(verbatim: item.sourceAppName ?? (item.isSnippet ? "片段" : "剪贴板"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(verbatim: Formatting.relativeDate(item.lastUsedAt))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(isCompact ? 8 : 10)
        .frame(width: isCompact ? 148 : 168, height: isCompact ? 168 : 236, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    accent.opacity(isSelected ? 0.26 : 0.14),
                                    accent.opacity(0.03)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    isSelected ? accent : (isHovering ? accent.opacity(0.6) : Color.primary.opacity(0.07)),
                    lineWidth: isSelected ? 2 : (isHovering ? 1.5 : 1)
                )
        )
        .shadow(
            color: .black.opacity(isSelected ? 0.20 : 0.07),
            radius: isSelected ? 8 : 2,
            x: 0,
            y: isSelected ? 3 : 2
        )
        .scaleEffect(isSelected ? 1.022 : (isHovering ? 1.008 : 1.0))
        .animation(.easeOut(duration: 0.16), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .zIndex(isSelected ? 1 : 0)
        .contentShape(RoundedRectangle(cornerRadius: 14))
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
        .help(item.displayTitle)
    }

    @ViewBuilder
    private var preview: some View {
        if item.isColor, let hex = item.colorHex {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: NSColor(hex: hex) ?? .gray))
                    .frame(height: isCompact ? 62 : 100)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
                Text(verbatim: hex)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
            }
        } else if item.isImage {
            if let path = item.imagePath, let image = NSImage(contentsOfFile: path) {
                // Fill the thumbnail box without letting very wide/tall images
                // report a huge intrinsic size back to the card. Both axes need
                // an explicit frame; clipping only the height is not enough.
                let thumbnailWidth: CGFloat = isCompact ? 132 : 148
                let thumbnailHeight: CGFloat = isCompact ? 74 : 112
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: thumbnailWidth, height: thumbnailHeight)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                placeholder("photo")
            }
        } else if item.isSnippet {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title ?? "未命名片段")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(isCompact ? 1 : 2)
                Text(verbatim: item.plainText ?? "")
                    .font(.system(size: 10))
                    .lineLimit(isCompact ? 3 : 6)
            }
        } else if item.isFile {
            VStack(alignment: .leading, spacing: 6) {
                if let first = item.filePaths.first, FileManager.default.fileExists(atPath: first) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                        .resizable()
                        .frame(width: isCompact ? 24 : 34, height: isCompact ? 24 : 34)
                } else {
                    Image(systemName: "doc")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: item.title ?? "文件")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(isCompact ? 1 : 2)
                if item.filePaths.count > 1 {
                    Text("等 \(item.filePaths.count) 个文件")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text(verbatim: item.plainText ?? item.title ?? "")
                .font(.system(size: 11))
                .lineLimit(isCompact ? 4 : 7)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func placeholder(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 28))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var accent: Color {
        if item.isColor, let hex = item.colorHex, let color = NSColor(hex: hex) {
            return Color(nsColor: color)
        }
        if item.isSnippet { return .teal }
        switch item.type {
        case ClipType.link:
            return .purple
        case ClipType.image:
            return .orange
        case ClipType.file:
            return .green
        default:
            return .blue
        }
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
