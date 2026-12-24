import AppKit
import SwiftUI

final class ListsManagerWindowController: NSWindowController {
    init(onDone: @escaping () -> Void) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 700),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "管理列表"
        window.backgroundColor = PasteTheme.dynamicNSColor(light: 0xFDF7EF, dark: 0x1C1C21)
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.contentView = NSHostingView(rootView: ListsManagerView(onDone: onDone))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func present() {
        window?.center()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}
