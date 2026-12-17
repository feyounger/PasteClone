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
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("粘贴栈")
                        .font(.title2.bold())
                    Text("按顺序粘贴到当前 App。按一次 \(shortcutDisplay) 粘贴下一项。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(manager.progressText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            if manager.pendingIDs.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "list.number")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text("没有待粘贴的条目")
                        .font(.system(size: 13, weight: .medium))
                    Text("在剪贴板面板中选中条目，点击“粘贴栈”，再选择“将选中项加入粘贴栈”。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(Array(manager.pendingIDs.enumerated()), id: \.element) { index, id in
                            if let item = Database.shared.item(id: id) {
                                row(index: index, item: item)
                            }
                        }
                    }
                    .padding(12)
                }
            }

            Divider()

            HStack {
                Button {
                    onPasteNext()
                } label: {
                    Label("粘贴下一项", systemImage: "arrow.down.doc")
                }
                .disabled(!manager.hasNext)

                Button {
                    onPasteAll()
                } label: {
                    Label("粘贴全部剩余项", systemImage: "rectangle.stack.fill")
                }
                .disabled(!manager.hasNext)

                Spacer()

                Button("倒序") {
                    manager.reversePending()
                }
                .disabled(manager.pendingIDs.count < 2)

                Button("清空") {
                    manager.clear()
                }
                .disabled(manager.totalCount == 0)

                Button("完成") {
                    onClose()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .frame(width: 560, height: 430)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func row(index: Int, item: ClipboardItem) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            Image(systemName: item.symbolName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.displayTitle)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(Formatting.listSubtitle(item))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)

            Button {
                manager.movePending(id: item.id, up: true)
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)
            .help("上移")

            Button {
                manager.movePending(id: item.id, up: false)
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(index >= manager.pendingIDs.count - 1)
            .help("下移")

            Button {
                manager.removePending(id: item.id)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("从粘贴栈移除")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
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
