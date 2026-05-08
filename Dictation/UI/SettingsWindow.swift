import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let permissions: PermissionsManager

    init(permissions: PermissionsManager) {
        self.permissions = permissions
        let host = NSHostingController(rootView: SettingsView(permissions: permissions))
        host.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = "Dictation Settings"
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 540, height: 400))
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        guard let window else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.level = .floating
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak window] in
            window?.level = .normal
        }
    }

    func windowWillClose(_ notification: Notification) {
        permissions.stopPolling()
        NSApp.setActivationPolicy(.accessory)
    }
}
