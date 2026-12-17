import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController {
    init() {
        let hostingView = NSHostingView(rootView: SettingsView(settings: AppSettings.shared))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 600),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "PasteClone 设置"
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        window.center()
        super.init(window: window)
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
