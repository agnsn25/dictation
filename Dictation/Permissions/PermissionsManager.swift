import AppKit
import AVFoundation
import ApplicationServices
import IOKit.hid
import Combine

enum PermissionStatus {
    case granted
    case denied
    case notDetermined

    var symbol: String {
        switch self {
        case .granted: return "checkmark.circle.fill"
        case .denied: return "exclamationmark.triangle.fill"
        case .notDetermined: return "circle.dashed"
        }
    }
}

final class PermissionsManager: ObservableObject {
    static let shared = PermissionsManager()

    @Published private(set) var microphone: PermissionStatus = .notDetermined
    @Published private(set) var accessibility: PermissionStatus = .notDetermined
    @Published private(set) var inputMonitoring: PermissionStatus = .notDetermined

    var allGranted: Bool {
        microphone == .granted && accessibility == .granted && inputMonitoring == .granted
    }

    private var pollTimer: Timer?

    private init() {
        refresh()
    }

    func refresh() {
        microphone = checkMicrophone()
        accessibility = checkAccessibility()
        inputMonitoring = checkInputMonitoring()
    }

    /// Poll periodically while onboarding window is open so toggles in System Settings
    /// reflect immediately.
    func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - Requests

    func requestMicrophone(completion: @escaping () -> Void = {}) {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
            DispatchQueue.main.async {
                self?.refresh()
                completion()
            }
        }
    }

    func promptAccessibility() {
        // Triggers the system prompt the first time; afterwards user must toggle manually.
        let opts = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(opts as CFDictionary)
        openSettings(.accessibility)
    }

    func promptInputMonitoring() {
        // No reliable programmatic prompt; just deeplink user to the right pane.
        openSettings(.inputMonitoring)
    }

    enum SettingsPane {
        case microphone, accessibility, inputMonitoring

        var url: URL {
            switch self {
            case .microphone:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
            case .accessibility:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
            case .inputMonitoring:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
            }
        }
    }

    func openSettings(_ pane: SettingsPane) {
        NSWorkspace.shared.open(pane.url)
    }

    // MARK: - Checks

    private func checkMicrophone() -> PermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .granted
        case .denied, .restricted: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func checkAccessibility() -> PermissionStatus {
        AXIsProcessTrusted() ? .granted : .denied
    }

    private func checkInputMonitoring() -> PermissionStatus {
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        switch access {
        case kIOHIDAccessTypeGranted: return .granted
        case kIOHIDAccessTypeDenied: return .denied
        case kIOHIDAccessTypeUnknown: return .notDetermined
        default: return .notDetermined
        }
    }
}
