import AppKit
import Carbon

struct KeyCombo: Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    /// Non-zero when the shortcut is a double-tap of one modifier key
    /// (for example ⌘ twice). `keyCode` and `carbonModifiers` are unused then.
    var doubleTapModifier: UInt32 = 0

    static let defaultTogglePanel = KeyCombo(
        keyCode: UInt32(kVK_ANSI_V),
        carbonModifiers: UInt32(cmdKey | shiftKey)
    )

    static let defaultStackNext = KeyCombo(
        keyCode: UInt32(kVK_ANSI_V),
        carbonModifiers: UInt32(cmdKey | optionKey)
    )

    static let doubleTapModifierMask = UInt32(cmdKey | optionKey | controlKey | shiftKey)

    static func doubleTap(_ modifier: UInt32) -> KeyCombo {
        KeyCombo(keyCode: 0, carbonModifiers: 0, doubleTapModifier: modifier)
    }

    static func isValidDoubleTapModifier(_ modifier: UInt32) -> Bool {
        modifier != 0
            && (modifier & ~doubleTapModifierMask) == 0
            && modifier.nonzeroBitCount == 1
    }

    var isDoubleTapShortcut: Bool {
        doubleTapModifier != 0
    }

    var isValidDoubleTapShortcut: Bool {
        isDoubleTapShortcut && Self.isValidDoubleTapModifier(doubleTapModifier)
    }

    var isValidGlobalShortcut: Bool {
        !isDoubleTapShortcut && carbonModifiers & UInt32(cmdKey | optionKey | controlKey) != 0
    }

    /// Either a Carbon-registerable key combination or a modifier double-tap.
    var isValidShortcut: Bool {
        isDoubleTapShortcut ? isValidDoubleTapShortcut : isValidGlobalShortcut
    }

    /// Stable identity used to detect settings changes.
    var signature: String {
        "\(keyCode)-\(carbonModifiers)-\(doubleTapModifier)"
    }

    var modifierSymbols: String {
        Self.symbols(forModifiers: isDoubleTapShortcut ? doubleTapModifier : carbonModifiers)
    }

    static func symbols(forModifiers modifiers: UInt32) -> String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result
    }

    var keyName: String {
        KeyCodeNames.name(for: keyCode)
    }

    var display: String {
        if isDoubleTapShortcut {
            return "双击 \(Self.symbols(forModifiers: doubleTapModifier))"
        }
        return modifierSymbols + keyName
    }

    var menuModifiers: NSEvent.ModifierFlags {
        guard !isDoubleTapShortcut else { return [] }
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbonModifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if carbonModifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if carbonModifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    /// Returns a lower-case key equivalent suitable for NSMenuItem, or nil
    /// for keys that are not normal menu key equivalents.
    var menuKeyEquivalent: String? {
        guard !isDoubleTapShortcut else { return nil }
        guard let name = KeyCodeNames.menuEquivalent(for: keyCode) else { return nil }
        return name
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }
}

enum KeyCodeNames {
    private static let names: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
        UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
        UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
        UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
        UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
        UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
        UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
        UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
        UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
        UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
        UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
        UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Semicolon): ";",
        UInt32(kVK_ANSI_Quote): "'", UInt32(kVK_ANSI_Comma): ",",
        UInt32(kVK_ANSI_Period): ".", UInt32(kVK_ANSI_Slash): "/",
        UInt32(kVK_ANSI_Grave): "`",
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Escape): "Esc", UInt32(kVK_Delete): "⌫",
        UInt32(kVK_ForwardDelete): "⌦", UInt32(kVK_LeftArrow): "←",
        UInt32(kVK_RightArrow): "→", UInt32(kVK_UpArrow): "↑",
        UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
        UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
        UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
    ]

    static func name(for keyCode: UInt32) -> String {
        names[keyCode] ?? "Key \(keyCode)"
    }

    static func menuEquivalent(for keyCode: UInt32) -> String? {
        guard let name = names[keyCode], name.count == 1 else { return nil }
        guard name.rangeOfCharacter(from: .alphanumerics) != nil else { return nil }
        return name.lowercased()
    }
}
