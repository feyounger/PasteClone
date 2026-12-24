import SwiftUI
import AppKit

struct PasteStackView: View {
    @ObservedObject var manager: PasteStackManager
    let shortcutDisplay: String
    let onPasteNext: () -> Void
    let onPasteAll: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(PasteTheme.blue.opacity(0.12))
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text("粘贴栈")
                        .font(.system(size: 22, weight: .bold))
                    Text("按顺序粘贴到当前 App。按一次 \(shortcutDisplay) 粘贴下一项。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if manager.totalCount > 0 {
                    Text(manager.progressText)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(PasteTheme.blue.opacity(0.11)))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Rectangle()
                .fill(PasteTheme.hairline)
                .frame(height: 1)

            if manager.pendingIDs.isEmpty {
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(PasteTheme.blue.opacity(0.10))
                        Image(systemName: "list.number")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(PasteTheme.blue)
                    }
                    .frame(width: 54, height: 54)
                    Text("没有待粘贴的条目")
                        .font(.system(size: 14, weight: .semibold))
                    Text("在剪贴板面板中选中条目，点击“粘贴栈”，再选择“将选中项加入粘贴栈”。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .frame(maxWidth: 330)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(Array(manager.pendingIDs.enumerated()), id: \.element) { index, id in
                            if let item = Database.shared.item(id: id) {
                                row(index: index, item: item)
                            }
                        }
                    }
                    .padding(14)
                }
            }

            Rectangle()
                .fill(PasteTheme.hairline)
                .frame(height: 1)

            HStack(spacing: 8) {
                Button {
                    onPasteNext()
                } label: {
                    Label("粘贴下一项", systemImage: "arrow.down.doc.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(PasteTheme.blue)
                .disabled(!manager.hasNext)

                Button {
                    onPasteAll()
                } label: {
                    Label("粘贴全部剩余项", systemImage: "rectangle.stack.fill")
                }
                .buttonStyle(.bordered)
                .disabled(!manager.hasNext)

                Spacer(minLength: 4)

                Button("倒序") {
                    manager.reversePending()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(manager.pendingIDs.count < 2)

                Button("清空") {
                    manager.clear()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .disabled(manager.totalCount == 0)

                Button("完成") {
                    onClose()
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(width: 560, height: 430)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
    }

    private func row(index: Int, item: ClipboardItem) -> some View {
        let accent = PasteTheme.accent(for: item)
        return HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(PasteTheme.blue)
                .frame(width: 22, height: 22)
                .background(Circle().fill(PasteTheme.blue.opacity(0.11)))

            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accent.opacity(0.15))
                Image(systemName: item.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.displayTitle)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(Formatting.listSubtitle(item))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)

            Button {
                manager.movePending(id: item.id, up: true)
            } label: {
                Image(systemName: "chevron.up")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)
            .help("上移")

            Button {
                manager.movePending(id: item.id, up: false)
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .disabled(index >= manager.pendingIDs.count - 1)
            .help("下移")

            Button {
                manager.removePending(id: item.id)
            } label: {
                Image(systemName: "minus.circle")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("从粘贴栈移除")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(PasteTheme.previewSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(PasteTheme.hairline, lineWidth: 1)
        )
    }
}

final class PasteStackWindowController: NSWindowController {
    init(
        shortcutDisplay: String,
        onPasteNext: @escaping () -> Void,
        onPasteAll: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 430),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "粘贴栈"
        window.backgroundColor = PasteTheme.dynamicNSColor(light: 0xFDF7EF, dark: 0x1C1C21)
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        let root = PasteStackView(
            manager: PasteStackManager.shared,
            shortcutDisplay: shortcutDisplay,
            onPasteNext: onPasteNext,
            onPasteAll: onPasteAll,
            onClose: { [weak self] in
                self?.window?.close()
                onClose()
            }
        )
        window.contentView = NSHostingView(rootView: root)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
