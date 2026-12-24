import AppKit
import Carbon

/// Listens for a double-tap of a single modifier key and reports it as a
/// global shortcut.
///
/// Carbon hot keys always require a regular key, so a modifier-only shortcut
/// cannot use `RegisterEventHotKey`. Instead this observes `flagsChanged`
/// events and uses `keyDown` to cancel partial taps. Global key monitoring
/// (other apps included) requires Accessibility permission.
final class DoubleTapShortcutMonitor {
    static let shared = DoubleTapShortcutMonitor()

    /// Maximum delay between the first tap's release and the second tap's press.
    static let doubleTapInterval: TimeInterval = 0.4

    /// Called on the main thread when the configured double-tap completes.
    var onTrigger: (() -> Void)?

    private var detector: DoubleTapModifierDetector?
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var isSuspended = false

    private init() {}

    deinit {
        removeMonitors()
    }

    /// Configures the double-tap shortcut. Pass nil to disable it.
    /// Invalid modifiers are rejected and disable monitoring.
    func configure(modifier: UInt32?) {
        if let modifier, KeyCombo.isValidDoubleTapModifier(modifier) {
            detector = DoubleTapModifierDetector(
                allowedModifiers: modifier,
                interval: Self.doubleTapInterval
            )
        } else {
            detector = nil
        }
        syncMonitors()
    }

    /// Temporarily stops listening (used while the shortcut recorder is active
    /// so that recording the current double-tap doesn't fire it).
    func setSuspended(_ suspended: Bool) {
        guard suspended != isSuspended else { return }
        isSuspended = suspended
        syncMonitors()
    }

    private func syncMonitors() {
        detector?.reset()
        let shouldMonitor = detector != nil && !isSuspended
        if shouldMonitor {
            guard globalMonitor == nil, localMonitor == nil else { return }
            let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handle(event)
            }
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                self?.handle(event)
                return event
            }
        } else {
            removeMonitors()
        }
    }

    private func removeMonitors() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }

    private func handle(_ event: NSEvent) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.handle(event)
            }
            return
        }
        guard var detector else { return }

        switch event.type {
        case .flagsChanged:
            let result = detector.handleFlagsChanged(
                modifiers: event.modifierFlags,
                timestamp: event.timestamp
            )
            self.detector = detector
            if case .doubleTap = result {
                onTrigger?()
            }
        case .keyDown:
            detector.handleKeyDown()
            self.detector = detector
        default:
            break
        }
    }
}
