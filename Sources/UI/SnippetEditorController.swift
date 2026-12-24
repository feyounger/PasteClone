import AppKit
import SwiftUI

final class SnippetEditorController: NSWindowController {
    init(
        item: ClipboardItem?,
        onSave: @escaping (String, String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 430),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = item == nil ? "新建片段" : "编辑片段"
        window.backgroundColor = PasteTheme.dynamicNSColor(light: 0xFDF7EF, dark: 0x1C1C21)
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        let view = SnippetEditorView(
            item: item,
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
        NSApp.activate()
    }
}
