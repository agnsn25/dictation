import AppKit
import AVFoundation
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var hotkeyMonitor: HotkeyMonitor?
    private var stateMachine: DictationStateMachine?
    private var recorder: AudioRecorder?
    private var groq: GroqClient?
    private var cleanup: ClaudeCleanupClient?
    private var injector: TextInjector?

    private var hudController: HUDWindowController?
    private var onboardingController: OnboardingWindowController?
    private var settingsController: SettingsWindowController?

    private var permissionsCancellable: AnyCancellable?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Triggered when user double-clicks the .app while it's already running.
        // Default LSUIElement behavior is "do nothing"; we surface Settings instead
        // so the app feels alive.
        if !flag {
            openSettings()
        }
        return true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        log("applicationDidFinishLaunching, pid=\(ProcessInfo.processInfo.processIdentifier)")

        let permissions = PermissionsManager.shared
        permissions.refresh()
        log("permissions: mic=\(permissions.microphone) ax=\(permissions.accessibility) input=\(permissions.inputMonitoring)")

        setupMenuBar()
        log("menu bar configured, statusItem=\(statusItem != nil)")
        setupPipeline()
        startHotkeyMonitor()

        hudController = HUDWindowController(state: AppStateModel.shared)

        let needsOnboarding = !SettingsStore.shared.onboardingCompleted || !permissions.allGranted
        log("onboardingCompleted=\(SettingsStore.shared.onboardingCompleted), needsOnboarding=\(needsOnboarding)")

        if needsOnboarding {
            showOnboarding()
        } else {
            requestMicrophoneIfNeeded()
        }

        log("Dictation ready. Hold Fn or Right-Option to dictate.")
    }

    // MARK: - Menu bar

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Dictation")
        item.button?.image?.isTemplate = true

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Dictation", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "Setup Wizard…", action: #selector(showOnboarding), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func openSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(permissions: PermissionsManager.shared)
        }
        settingsController?.show()
    }

    @objc private func showOnboarding() {
        log("showOnboarding called")
        if onboardingController == nil {
            onboardingController = OnboardingWindowController(permissions: PermissionsManager.shared) { [weak self] in
                log("onboarding closed")
                self?.onboardingController = nil
                SettingsStore.shared.onboardingCompleted = true
            }
        }
        onboardingController?.show()
        if let win = onboardingController?.window {
            log("showOnboarding done — key=\(win.isKeyWindow), visible=\(win.isVisible), frame=\(win.frame), screen=\(win.screen?.frame ?? .zero), level=\(win.level.rawValue)")
        }
    }

    // MARK: - Pipeline wiring

    private func setupPipeline() {
        let recorder = AudioRecorder()
        let groq = GroqClient()
        let cleanup = ClaudeCleanupClient()
        let injector = TextInjector()
        let stateModel = AppStateModel.shared

        recorder.onLevel = { rms in
            DispatchQueue.main.async { stateModel.setLevel(rms) }
        }

        let stateMachine = DictationStateMachine(
            recorder: recorder,
            groq: groq,
            cleanup: cleanup,
            injector: injector,
            onStateChange: { state in
                Task { @MainActor in
                    stateModel.ingest(state)
                    log("state → \(state)")
                }
            }
        )

        self.recorder = recorder
        self.groq = groq
        self.cleanup = cleanup
        self.injector = injector
        self.stateMachine = stateMachine
    }

    private func startHotkeyMonitor() {
        let monitor = HotkeyMonitor(
            onPressed: { [weak self] in
                Task { await self?.stateMachine?.process(.hotkeyPressed) }
            },
            onReleased: { [weak self] in
                Task { await self?.stateMachine?.process(.hotkeyReleased) }
            },
            onCancel: { [weak self] in
                Task { await self?.stateMachine?.process(.cancel) }
            }
        )
        do {
            try monitor.start()
            self.hotkeyMonitor = monitor
        } catch {
            log("HotkeyMonitor failed to start: \(error). Grant Input Monitoring in System Settings → Privacy & Security.")
        }
    }

    // MARK: - Mic prompt

    private func requestMicrophoneIfNeeded() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                log("Microphone access \(granted ? "granted" : "denied").")
            }
        case .denied, .restricted:
            log("Microphone access denied. Grant in System Settings → Privacy & Security → Microphone.")
        case .authorized:
            break
        @unknown default:
            break
        }
    }
}
