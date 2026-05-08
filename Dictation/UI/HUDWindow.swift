import AppKit
import Combine
import SwiftUI

/// Floating, non-activating, always-on-top HUD pill anchored to the bottom-center
/// of the active screen. Visible only when AppStateModel.hud != .idle.
@MainActor
final class HUDWindowController {
    private let panel: NSPanel
    private let host: NSHostingController<HUDView>
    private var cancellable: AnyCancellable?
    private let state: AppStateModel

    init(state: AppStateModel) {
        self.state = state
        self.host = NSHostingController(rootView: HUDView(state: state))

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.contentViewController = host
        panel.alphaValue = 0
        self.panel = panel

        cancellable = state.$hud.sink { [weak self] hud in
            self?.handle(hud)
        }
    }

    deinit {
        cancellable?.cancel()
        Task { @MainActor [panel] in
            panel.orderOut(nil)
        }
    }

    private func handle(_ hud: AppStateModel.HUDState) {
        if hud == .idle {
            fadeOut()
        } else {
            position()
            fadeIn()
        }
    }

    private func position() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        // Sized by SwiftUI; we re-fit the panel to its content.
        host.view.layoutSubtreeIfNeeded()
        let fit = host.sizeThatFits(in: NSSize(width: 600, height: 80))
        let size = NSSize(width: max(140, fit.width), height: max(36, fit.height))
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.minY + 96
        )
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func fadeIn() {
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1
        }
    }

    private func fadeOut() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            if self?.state.hud == .idle {
                self?.panel.orderOut(nil)
            }
        })
    }
}
