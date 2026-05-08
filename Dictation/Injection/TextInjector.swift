import AppKit
import CoreGraphics

/// Pastes text into the frontmost app's current text field by:
/// 1. snapshotting the current pasteboard (full fidelity, all types per item),
/// 2. writing the dictation text as a single string item,
/// 3. synthesizing Cmd+V at the HID event tap,
/// 4. waiting `restoreDelay` ms (per-app tunable),
/// 5. restoring the original pasteboard contents (if enabled).
final class TextInjector {
    private let pasteboard = PasteboardManager()

    func inject(text: String) throws {
        guard !text.isEmpty else { return }

        let settings = SettingsStore.shared
        let snapshot = pasteboard.capture()
        pasteboard.writeText(text)

        try simulateCmdV()

        guard settings.restoreClipboard else { return }

        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let delayMs = settings.perAppPasteDelaysMs[bundle ?? ""] ?? settings.pasteRestoreDelayMs
        let delay = TimeInterval(delayMs) / 1000.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [pasteboard] in
            pasteboard.restore(snapshot)
        }
    }

    private func simulateCmdV() throws {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        let vKey: CGKeyCode = 9 // 'v'

        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        up?.flags = .maskCommand

        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
