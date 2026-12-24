import AppKit
import Carbon

final class HotKeyManager {
    static let shared = HotKeyManager()

    var onTogglePanel: (() -> Void)?
    var onStackNext: (() -> Void)?

    private var hotKeyRefs: [EventHotKeyRef] = []
    private var handlerRef: EventHandlerRef?

    private init() {}

    deinit {
        unregister()
    }

    /// Registers (or re-registers) the panel hotkey and the Paste Stack
    /// "paste next" hotkey. Returns which registrations succeeded.
    ///
    /// A double-tap panel shortcut has no Carbon key to register; it is
    /// accepted here and handled by `DoubleTapShortcutMonitor` instead.
    @discardableResult
    func configure(main: KeyCombo, stackNext: KeyCombo) -> (main: Bool, stack: Bool) {
        removeHotKeys()
        guard ensureHandler() else { return (false, false) }
        let mainOK: Bool
        if main.isDoubleTapShortcut {
            mainOK = main.isValidDoubleTapShortcut
        } else {
            mainOK = registerOne(main, id: 1)
        }
        let stackOK = registerOne(stackNext, id: 2)
        return (mainOK, stackOK)
    }

    func unregister() {
        removeHotKeys()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
    }

    private func removeHotKeys() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func ensureHandler() -> Bool {
        if handlerRef != nil { return true }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let paramStatus = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard paramStatus == noErr else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                switch hotKeyID.id {
                case 1:
                    manager.onTogglePanel?()
                case 2:
                    manager.onStackNext?()
                default:
                    break
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
        guard status == noErr else {
            fputs("[PasteClone][hotkey] InstallEventHandler failed: \(status)\n", stderr)
            handlerRef = nil
            return false
        }
        return true
    }

    private func registerOne(_ combo: KeyCombo, id: UInt32) -> Bool {
        guard combo.isValidGlobalShortcut else {
            fputs("[PasteClone][hotkey] invalid shortcut id=\(id)\n", stderr)
            return false
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x50415354), id: id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else {
            fputs("[PasteClone][hotkey] RegisterEventHotKey failed id=\(id) status=\(status)\n", stderr)
            return false
        }
        hotKeyRefs.append(ref)
        return true
    }
}
