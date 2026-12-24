import SwiftUI
import AppKit

struct TextItemEditorView: View {
    @State private var title: String
    @State private var content: String
    private let heading: String
    private let titlePlaceholder: String
    private let contentLabel: String
    private let footnote: String
    private let requiresContent: Bool
    private let onSave: (String, String) -> Void
    private let onCancel: () -> Void

    init(
        heading: String,
        titlePlaceholder: String = "标题（可选）",
        contentLabel: String,
        footnote: String,
        initialTitle: String,
        initialContent: String,
        requiresContent: Bool = true,
        onSave: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _title = State(initialValue: initialTitle)
        _content = State(initialValue: initialContent)
        self.heading = heading
        self.titlePlaceholder = titlePlaceholder
        self.contentLabel = contentLabel
        self.footnote = footnote
        self.requiresContent = requiresContent
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(PasteTheme.blue.opacity(0.12))
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(PasteTheme.blue)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(heading)
                        .font(.system(size: 22, weight: .bold))
                    Text("修改后的内容会立刻同步到你的剪贴板历史。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel("标题")
                TextField(titlePlaceholder, text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .padding(.horizontal, 13)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(PasteTheme.previewSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(PasteTheme.hairline, lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 7) {
                fieldLabel(contentLabel)
                TextEditor(text: $content)
                    .font(.system(size: 13.5))
                    .lineSpacing(2)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(PasteTheme.previewSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(PasteTheme.hairline, lineWidth: 1)
                    )
            }

            Text(footnote)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button("保存") {
                    onSave(title, content)
                }
                .buttonStyle(.borderedProminent)
                .tint(PasteTheme.blue)
                .keyboardShortcut(.defaultAction)
                .disabled(requiresContent && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 560, height: 460)
        .background(PasteTheme.panelBackground)
        .tint(PasteTheme.blue)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 2)
    }
}

final class TextItemEditorController: NSWindowController {
    init(
        windowTitle: String,
        heading: String,
        contentLabel: String,
        footnote: String,
        initialTitle: String,
        initialContent: String,
        requiresContent: Bool = true,
        onSave: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = windowTitle
        window.backgroundColor = PasteTheme.dynamicNSColor(light: 0xFDF7EF, dark: 0x1C1C21)
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        let view = TextItemEditorView(
            heading: heading,
            contentLabel: contentLabel,
            footnote: footnote,
            initialTitle: initialTitle,
            initialContent: initialContent,
            requiresContent: requiresContent,
            onSave: { [weak self] title, content in
                self?.window?.close()
                onSave(title, content)
            },
            onCancel: { [weak self] in
                self?.window?.close()
                onCancel()
            }
        )
        window.contentView = NSHostingView(rootView: view)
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
