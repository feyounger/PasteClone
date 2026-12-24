import AppKit
import Carbon

/// Pure state machine that recognizes a double-tap of a single modifier key.
///
/// A tap is a clean press-and-release of exactly one allowed modifier: no
/// other modifier may be held and no regular key may be pressed in between.
/// The two taps must be back-to-back, and the second tap has to start within
/// `interval` of the first tap's release. The double-tap is reported when the
/// second tap is released cleanly.
struct DoubleTapModifierDetector {
    enum Result: Equatable {
        case firstTap(UInt32)
        case doubleTap(UInt32)
    }

    /// Carbon modifier bits that count as a single tap: a single bit out of
    /// ⌘ / ⌥ / ⌃ / ⇧. Other modifiers invalidate the sequence.
    let allowedModifiers: UInt32
    /// Maximum delay between the first tap's release and the second tap's press.
    let interval: TimeInterval

    private var previousMask: UInt32 = 0
    private var cleanPress = false
    private var pendingTap: (modifier: UInt32, releasedAt: TimeInterval)?
    private var armedModifier: UInt32 = 0

    init(allowedModifiers: UInt32, interval: TimeInterval) {
        self.allowedModifiers = allowedModifiers & KeyCombo.doubleTapModifierMask
        self.interval = interval
    }

    /// Modifier of a first tap that is waiting for its second tap, if any.
    var pendingTapModifier: UInt32? {
        pendingTap?.modifier
    }

    mutating func reset() {
        previousMask = 0
        cleanPress = false
        pendingTap = nil
        armedModifier = 0
    }

    /// Called for every key-down event. Typing a key (for example ⌘C) is not
    /// a tap, and typing between two taps also breaks the sequence.
    mutating func handleKeyDown() {
        pendingTap = nil
        armedModifier = 0
        cleanPress = false
    }

    /// Call for every `flagsChanged` event. Returns a result only when a tap
    /// completes or when the second tap of a double-tap completes.
    mutating func handleFlagsChanged(
        modifiers: NSEvent.ModifierFlags,
        timestamp: TimeInterval
    ) -> Result? {
        let mask = KeyCombo.carbonModifiers(from: modifiers) & KeyCombo.doubleTapModifierMask
        let previous = previousMask
        guard mask != previous else { return nil }
        previousMask = mask

        if mask == 0 {
            let wasCleanTap = cleanPress && isSingleAllowed(previous)
            cleanPress = false
            guard wasCleanTap else {
                pendingTap = nil
                armedModifier = 0
                return nil
            }
            if armedModifier == previous {
                armedModifier = 0
                pendingTap = nil
                return .doubleTap(previous)
            }
            armedModifier = 0
            pendingTap = (previous, timestamp)
            return .firstTap(previous)
        }

        guard isSingleAllowed(mask) else {
            // Another modifier is involved (for example ⌘⇧): not a lone tap.
            cleanPress = false
            armedModifier = 0
            pendingTap = nil
            return nil
        }

        if previous == 0 {
            cleanPress = true
            if let pendingTap,
               pendingTap.modifier == mask,
               timestamp >= pendingTap.releasedAt,
               timestamp - pendingTap.releasedAt <= interval {
                armedModifier = mask
            } else {
                armedModifier = 0
                pendingTap = nil
            }
        } else {
            // Leaving another modifier state directly into our modifier is
            // not a clean press (for example ⌘⇧ → ⇧ after releasing ⌘).
            cleanPress = false
            armedModifier = 0
            pendingTap = nil
        }
        return nil
    }

    private func isSingleAllowed(_ modifier: UInt32) -> Bool {
        modifier != 0
            && (modifier & ~allowedModifiers) == 0
            && modifier.nonzeroBitCount == 1
    }
}
