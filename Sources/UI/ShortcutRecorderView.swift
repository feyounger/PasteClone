import SwiftUI
import AppKit
import Carbon

final class ShortcutRecorderModel: ObservableObject {
    @Published var isRecording = false
    private var monitor: Any?

    func start(handler: @escaping (KeyCombo) -> Void) {
        stop()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                self.stop()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let carbon = KeyCombo.carbonModifiers(from: flags)
            guard carbon & UInt32(cmdKey | optionKey | controlKey) != 0 else {
                NSSound.beep()
                return nil
            }
            self.stop()
            handler(KeyCombo(keyCode: UInt32(event.keyCode), carbonModifiers: carbon))
            return nil
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

struct ShortcutRecorderButton: View {
    let title: String
    @Binding var combo: KeyCombo
    @StateObject private var model = ShortcutRecorderModel()

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if model.isRecording {
                    model.stop()
                } else {
                    model.start { newCombo in
                        combo = newCombo
                    }
                }
            } label: {
                Text(model.isRecording ? "请按下快捷键…（Esc 取消）" : combo.display)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .frame(minWidth: 180)
            }
            if model.isRecording {
                Text("需包含 ⌘、⌥ 或 ⌃")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear {
            model.stop()
        }
        .help(title)
    }
}
