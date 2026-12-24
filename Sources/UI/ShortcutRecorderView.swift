import SwiftUI
import AppKit
import Carbon

final class ShortcutRecorderModel: ObservableObject {
    @Published var isRecording = false
    @Published private(set) var pendingModifierSymbol: String?

    private static weak var activeModel: ShortcutRecorderModel?

    private var monitor: Any?
    private var detector: DoubleTapModifierDetector?
    private var handler: ((KeyCombo) -> Void)?

    /// Starts capturing a new shortcut. When `allowsDoubleTap` is true, a
    /// double-tap of a single modifier (for example ⌘ twice) is accepted too.
    func start(allowsDoubleTap: Bool, handler: @escaping (KeyCombo) -> Void) {
        Self.activeModel?.stop()
        stop()

        self.handler = handler
        isRecording = true
        pendingModifierSymbol = nil
        if allowsDoubleTap {
            detector = DoubleTapModifierDetector(
                allowedModifiers: KeyCombo.doubleTapModifierMask,
                interval: DoubleTapShortcutMonitor.doubleTapInterval
            )
        }

        // Pause the registered shortcuts so recording the current one doesn't
        // fire it and close/interrupt this window.
        Self.activeModel = self
        NotificationCenter.default.post(
            name: .shortcutRecordingDidChange,
            object: self,
            userInfo: ["isRecording": true]
        )

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            switch event.type {
            case .flagsChanged:
                self.handleFlagsChanged(event)
                return event
            case .keyDown:
                self.handleKeyDown(event)
                return nil
            default:
                return event
            }
        }
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard var detector else { return }
        let result = detector.handleFlagsChanged(
            modifiers: event.modifierFlags,
            timestamp: event.timestamp
        )
        self.detector = detector

        switch result {
        case .some(.firstTap(let modifier)):
            pendingModifierSymbol = KeyCombo.symbols(forModifiers: modifier)
        case .some(.doubleTap(let modifier)):
            finish(KeyCombo.doubleTap(modifier))
        case .none:
            pendingModifierSymbol = detector.pendingTapModifier.map {
                KeyCombo.symbols(forModifiers: $0)
            }
        }
    }

    private func handleKeyDown(_ event: NSEvent) {
        detector?.handleKeyDown()
        pendingModifierSymbol = nil

        if event.keyCode == UInt16(kVK_Escape) {
            stop()
            return
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let carbon = KeyCombo.carbonModifiers(from: flags)
        guard carbon & UInt32(cmdKey | optionKey | controlKey) != 0 else {
            NSSound.beep()
            return
        }
        finish(KeyCombo(keyCode: UInt32(event.keyCode), carbonModifiers: carbon))
    }

    private func finish(_ combo: KeyCombo) {
        let handler = self.handler
        stop()
        handler?(combo)
    }

    func stop() {
        let wasRecording = isRecording
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        detector = nil
        handler = nil
        pendingModifierSymbol = nil
        isRecording = false
        if Self.activeModel === self {
            Self.activeModel = nil
        }
        if wasRecording {
            NotificationCenter.default.post(
                name: .shortcutRecordingDidChange,
                object: self,
                userInfo: ["isRecording": false]
            )
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

struct ShortcutRecorderButton: View {
    let title: String
    @Binding var combo: KeyCombo
    var allowsDoubleTap = false
    @StateObject private var model = ShortcutRecorderModel()

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if model.isRecording {
                    model.stop()
                } else {
                    model.start(allowsDoubleTap: allowsDoubleTap) { newCombo in
                        combo = newCombo
                    }
                }
            } label: {
                Text(model.isRecording ? "请按下快捷键…（Esc 取消）" : combo.display)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .frame(minWidth: 180)
            }
            if model.isRecording {
                Text(recordingHint)
                    .font(.caption)
                    .foregroundStyle(model.pendingModifierSymbol == nil ? Color.orange : Color.green)
                    .lineLimit(2)
            }
        }
        .onDisappear {
            model.stop()
        }
        .help(title)
    }

    private var recordingHint: String {
        if let symbol = model.pendingModifierSymbol {
            return "再按一次 \(symbol) 完成双击"
        }
        if allowsDoubleTap {
            return "组合键，或双击单个 ⌘ / ⌥ / ⌃ / ⇧"
        }
        return "需包含 ⌘、⌥ 或 ⌃"
    }
}
