import SwiftUI

struct OnboardingView: View {
    @ObservedObject var permissions: PermissionsManager
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Welcome to Dictation")
                    .font(.system(size: 22, weight: .semibold))
                Text("Hold Fn (or Right-Option) in any app, speak, release. The transcript is pasted at your cursor.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                Text("Grant three permissions")
                    .font(.headline)

                permissionRow(
                    title: "Microphone",
                    detail: "So Dictation can hear you.",
                    status: permissions.microphone,
                    actionLabel: permissions.microphone == .notDetermined ? "Request Access" : "Open Settings"
                ) {
                    if permissions.microphone == .notDetermined {
                        permissions.requestMicrophone()
                    } else {
                        permissions.openSettings(.microphone)
                    }
                }

                permissionRow(
                    title: "Accessibility",
                    detail: "Lets Dictation paste into other apps via ⌘V.",
                    status: permissions.accessibility,
                    actionLabel: "Open Settings"
                ) {
                    permissions.promptAccessibility()
                }

                permissionRow(
                    title: "Input Monitoring",
                    detail: "Lets Dictation see when you hold Fn or Right-Option globally.",
                    status: permissions.inputMonitoring,
                    actionLabel: "Open Settings"
                ) {
                    permissions.promptInputMonitoring()
                }
            }

            if !permissions.allGranted {
                Text("After toggling Accessibility or Input Monitoring, you may need to relaunch Dictation for changes to take effect.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(permissions.allGranted ? "Done" : "I'll finish later") {
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
            }
        }
        .padding(28)
        .frame(width: 460)
        .onAppear { permissions.startPolling() }
        .onDisappear { permissions.stopPolling() }
    }

    @ViewBuilder
    private func permissionRow(
        title: String,
        detail: String,
        status: PermissionStatus,
        actionLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: status.symbol)
                .font(.system(size: 22))
                .foregroundStyle(color(for: status))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14, weight: .medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if status != .granted {
                Button(actionLabel, action: action)
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 4)
    }

    private func color(for status: PermissionStatus) -> Color {
        switch status {
        case .granted: return .green
        case .denied: return .orange
        case .notDetermined: return .secondary
        }
    }
}
