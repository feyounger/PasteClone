import Foundation
import AppKit
import Darwin

let arguments = CommandLine.arguments
let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

if let index = arguments.firstIndex(of: "--data-dir"), arguments.indices.contains(index + 1) {
    AppPaths.dataDirOverride = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
}

if arguments.contains("--help") || arguments.contains("-h") {
    print("""
    PasteClone \(appVersion) — native macOS clipboard manager prototype

    Usage:
      PasteClone [--data-dir PATH]

    Debug/test arguments:
      --self-test                 Run headless database/search/cleanup tests.
      --demo-data                 Insert sample items if the database is empty.
      --show-panel                Show the clipboard panel at launch.
      --screenshot PATH           Show panel, write a PNG of it, then quit.
      --screenshot-settings PATH  Present settings, write a PNG, then quit.
      --show-settings             Present the settings window at launch.
      --screenshot-snippet-editor PATH
      --show-snippet-editor       Present the snippet editor at launch.
      --screenshot-lists-manager PATH
      --show-lists-manager        Present the lists manager at launch.
      --select-list NAME          Select a list by name after opening the panel.
      --select-row N              Select row N after opening the panel.
      --show-filters              Reveal the optional filter strip for screenshots.
      --data-dir PATH             Use an isolated data directory.
    """)
    exit(0)
}

if arguments.contains("--version") {
    print("PasteClone \(appVersion)")
    exit(0)
}

if arguments.contains("--self-test") {
    if AppPaths.dataDirOverride == nil {
        AppPaths.dataDirOverride = FileManager.default.temporaryDirectory
            .appendingPathComponent("PasteCloneSelfTest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.removeItem(at: AppPaths.dataDirOverride!)
    }
    let code = SelfTest.run()
    exit(code)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
