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
        VStack(alignment: .leading, spacing: 12) {
            Text(heading)
                .font(.headline)

            TextField(titlePlaceholder, text: $title)
                .textFieldStyle(.roundedBorder)

            Text(contentLabel)
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $content)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                )

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("取消") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
                Button("保存") {
                    onSave(title, content)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(requiresContent && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520, height: 430)
        .background(Color(nsColor: .windowBackgroundColor))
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
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 430),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = windowTitle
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
