import CoreGraphics

/// Watches the Fn / Globe modifier flag.
struct FnKeyStrategy {
    private var held = false

    /// - Returns: whether Fn is currently held after processing this event.
    mutating func update(type: CGEventType, event: CGEvent) -> Bool {
        if type == .flagsChanged {
            let flags = event.flags
            held = flags.contains(.maskSecondaryFn)
        }
        return held
    }
}
