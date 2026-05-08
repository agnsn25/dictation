import CoreGraphics

/// Fallback push-to-talk: hold Right-Option (keycode 61).
///
/// Right-Option is rarely used as a modifier in everyday typing on US layouts,
/// and crucially it can be tracked via flagsChanged + flag mask, which is
/// more reliable than keyDown/keyUp for held modifiers (no auto-repeat noise).
///
/// Detection: when the .maskAlternate flag is set AND the event's keycode
/// reports it was Right-Option that toggled (keycode 61 vs Left-Option's 58),
/// we consider it held. Release is when .maskAlternate clears.
struct FallbackHotkeyStrategy {
    private var held = false

    private static let rightOptionKeycode: Int64 = 61

    mutating func update(type: CGEventType, event: CGEvent) -> Bool {
        guard type == .flagsChanged else { return held }

        let flags = event.flags
        let alternateOn = flags.contains(.maskAlternate)
        let keycode = event.getIntegerValueField(.keyboardEventKeycode)

        // Only react when *this* event is the one toggling Right-Option.
        if keycode == Self.rightOptionKeycode {
            held = alternateOn
        } else if !alternateOn {
            // Any flagsChanged that drops .maskAlternate releases us, even if
            // the user simultaneously released a different alt key first.
            held = false
        }
        return held
    }
}
