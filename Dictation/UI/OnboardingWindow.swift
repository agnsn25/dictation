import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void
    private weak var permissions: PermissionsManager?

    init(permissions: PermissionsManager, onClose: @escaping () -> Void) {
        self.permissions = permissions
        self.onClose = onClose
        // OnboardingView's Done button just closes the window; cleanup happens
        // in windowWillClose, so we never run our teardown twice.
        let view = OnboardingView(permissions: permissions, onClose: {
            NSApp.keyWindow?.close()
        })
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable]
        window.title = "Dictation Setup"
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 520, height: 460))
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        guard let window else { return }
        // LSUIElement apps need a temporary policy switch to .regular so
        // user-facing windows can become key when another app has focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // Briefly float the window so it lands above the previously-focused
        // app (e.g. Claude). Drop back to normal once it's settled.
        window.level = .floating
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak window] in
            window?.level = .normal
        }
    }

    func windowWillClose(_ notification: Notification) {
        permissions?.stopPolling()
        NSApp.setActivationPolicy(.accessory)
        onClose()
    }
}
