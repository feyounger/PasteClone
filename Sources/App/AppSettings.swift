import Foundation
import Combine
import Carbon

enum PasteActionMode: String, CaseIterable, Identifiable {
    case autoPaste
    case copyOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .autoPaste: return "直接粘贴到当前 App"
        case .copyOnly: return "仅复制到剪贴板"
        }
    }
}

enum CardClickBehavior: String, CaseIterable, Identifiable {
    case singleClickPaste
    case doubleClickOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singleClickPaste: return "单击等待双击间隔后粘贴"
        case .doubleClickOnly: return "单击只选中，双击才粘贴"
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var monitorEnabled: Bool {
        didSet {
            defaults.set(monitorEnabled, forKey: Keys.monitorEnabled)
            notifyChange()
        }
    }

    @Published var retentionDays: Int {
        didSet {
            defaults.set(retentionDays, forKey: Keys.retentionDays)
            notifyChange()
        }
    }

    @Published var maxItems: Int {
        didSet {
            defaults.set(maxItems, forKey: Keys.maxItems)
            notifyChange()
        }
    }

    @Published var excludedAppsText: String {
        didSet {
            defaults.set(excludedAppsText, forKey: Keys.excludedAppsText)
            notifyChange()
        }
    }

    @Published var pasteActionMode: PasteActionMode {
        didSet {
            defaults.set(pasteActionMode.rawValue, forKey: Keys.pasteActionMode)
            notifyChange()
        }
    }

    @Published var clickBehavior: CardClickBehavior {
        didSet {
            defaults.set(clickBehavior.rawValue, forKey: Keys.clickBehavior)
            notifyChange()
        }
    }

    @Published var secureInputProtection: Bool {
        didSet {
            defaults.set(secureInputProtection, forKey: Keys.secureInputProtection)
            notifyChange()
        }
    }

    @Published var compactMode: Bool {
        didSet {
            defaults.set(compactMode, forKey: Keys.compactMode)
            notifyChange()
        }
    }

    @Published var mainShortcut: KeyCombo {
        didSet {
            defaults.set(Int(mainShortcut.keyCode), forKey: Keys.mainShortcutKeyCode)
            defaults.set(Int(mainShortcut.carbonModifiers), forKey: Keys.mainShortcutModifiers)
            defaults.set(Int(mainShortcut.doubleTapModifier), forKey: Keys.mainShortcutDoubleTapModifier)
            notifyChange()
        }
    }

    @Published var stackNextShortcut: KeyCombo {
        didSet {
            defaults.set(Int(stackNextShortcut.keyCode), forKey: Keys.stackShortcutKeyCode)
            defaults.set(Int(stackNextShortcut.carbonModifiers), forKey: Keys.stackShortcutModifiers)
            notifyChange()
        }
    }

    var excludedBundleIdentifiers: Set<String> {
        Set(
            excludedAppsText
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        )
    }

    /// Password managers and Keychain Access are skipped regardless of the
    /// manual exclusion list so secrets are not stored by accident.
    static let builtInSecretProtectedBundleIDs: Set<String> = [
        "com.agilebits.onepassword7",
        "com.1password.1password",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "com.dashlane.dashlane",
        "org.keepassxc.keepassxc",
        "in.sinew.Enpass-Desktop",
        "com.apple.keychainaccess"
    ]

    func isExcludedApp(bundleID: String) -> Bool {
        if excludedBundleIdentifiers.contains(bundleID) { return true }
        return secureInputProtection && Self.builtInSecretProtectedBundleIDs.contains(bundleID)
    }

    func setExcluded(_ bundleID: String, excluded: Bool) {
        var lines = excludedAppsText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if excluded {
            if !lines.contains(bundleID) {
                lines.append(bundleID)
            }
        } else {
            lines.removeAll { $0 == bundleID }
        }
        let updated = lines.joined(separator: "\n")
        if updated != excludedAppsText {
            excludedAppsText = updated
        }
    }

    private enum Keys {
        static let monitorEnabled = "PasteClone.monitorEnabled"
        static let retentionDays = "PasteClone.retentionDays"
        static let maxItems = "PasteClone.maxItems"
        static let excludedAppsText = "PasteClone.excludedAppsText"
        static let pasteActionMode = "PasteClone.pasteActionMode"
        static let clickBehavior = "PasteClone.clickBehavior"
        static let secureInputProtection = "PasteClone.secureInputProtection"
        static let compactMode = "PasteClone.compactMode"
        static let mainShortcutKeyCode = "PasteClone.mainShortcutKeyCode"
        static let mainShortcutModifiers = "PasteClone.mainShortcutModifiers"
        static let mainShortcutDoubleTapModifier = "PasteClone.mainShortcutDoubleTapModifier"
        static let stackShortcutKeyCode = "PasteClone.stackShortcutKeyCode"
        static let stackShortcutModifiers = "PasteClone.stackShortcutModifiers"
    }

    private init() {
        monitorEnabled = defaults.object(forKey: Keys.monitorEnabled) as? Bool ?? true
        retentionDays = defaults.object(forKey: Keys.retentionDays) as? Int ?? 30
        maxItems = defaults.object(forKey: Keys.maxItems) as? Int ?? 5000
        excludedAppsText = defaults.string(forKey: Keys.excludedAppsText) ?? ""
        pasteActionMode = PasteActionMode(
            rawValue: defaults.string(forKey: Keys.pasteActionMode) ?? ""
        ) ?? .autoPaste
        clickBehavior = CardClickBehavior(
            rawValue: defaults.string(forKey: Keys.clickBehavior) ?? ""
        ) ?? .doubleClickOnly
        secureInputProtection = defaults.object(forKey: Keys.secureInputProtection) as? Bool ?? true
        compactMode = defaults.bool(forKey: Keys.compactMode)
        mainShortcut = KeyCombo(
            keyCode: UInt32(defaults.object(forKey: Keys.mainShortcutKeyCode) as? Int ?? Int(kVK_ANSI_V)),
            carbonModifiers: UInt32(defaults.object(forKey: Keys.mainShortcutModifiers) as? Int ?? Int(cmdKey | shiftKey)),
            doubleTapModifier: UInt32(defaults.object(forKey: Keys.mainShortcutDoubleTapModifier) as? Int ?? 0)
        )
        stackNextShortcut = KeyCombo(
            keyCode: UInt32(defaults.object(forKey: Keys.stackShortcutKeyCode) as? Int ?? Int(kVK_ANSI_V)),
            carbonModifiers: UInt32(defaults.object(forKey: Keys.stackShortcutModifiers) as? Int ?? Int(cmdKey | optionKey))
        )
    }

    private func notifyChange() {
        NotificationCenter.default.post(name: .settingsDidChange, object: self)
    }
}
