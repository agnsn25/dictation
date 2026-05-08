import AppKit
import CoreGraphics

enum HotkeyMonitorError: Error, CustomStringConvertible {
    case eventTapCreationFailed
    case missingPermissions

    var description: String {
        switch self {
        case .eventTapCreationFailed: return "Failed to create CGEventTap"
        case .missingPermissions: return "Input Monitoring permission required"
        }
    }
}

/// Global hotkey monitor that runs Fn + Right-Option strategies side-by-side.
/// Either firing produces the same press/release callbacks.
final class HotkeyMonitor {
    private let onPressed: () -> Void
    private let onReleased: () -> Void
    private let onCancel: () -> Void

    private var fnStrategy = FnKeyStrategy()
    private var fallbackStrategy = FallbackHotkeyStrategy()

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// True when *any* strategy is currently in the held state.
    private var isHeld = false

    init(onPressed: @escaping () -> Void,
         onReleased: @escaping () -> Void,
         onCancel: @escaping () -> Void) {
        self.onPressed = onPressed
        self.onReleased = onReleased
        self.onCancel = onCancel
    }

    func start() throws {
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let unmanagedSelf = Unmanaged.passUnretained(self)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                monitor.handle(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: unmanagedSelf.toOpaque()
        ) else {
            throw HotkeyMonitorError.eventTapCreationFailed
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    deinit { stop() }

    private func handle(type: CGEventType, event: CGEvent) {
        // Esc cancels regardless of state.
        if type == .keyDown, event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            onCancel()
            return
        }

        let fnHeld = fnStrategy.update(type: type, event: event)
        let fallbackHeld = fallbackStrategy.update(type: type, event: event)
        let nowHeld = fnHeld || fallbackHeld

        if nowHeld != isHeld {
            isHeld = nowHeld
            if nowHeld { onPressed() } else { onReleased() }
        }
    }
}
