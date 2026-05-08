import SwiftUI

struct SettingsView: View {
    @ObservedObject var permissions: PermissionsManager

    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            APIKeysView()
                .tabItem { Label("API Keys", systemImage: "key") }
            PermissionsTabView(permissions: permissions)
                .tabItem { Label("Permissions", systemImage: "lock.shield") }
        }
        .frame(width: 520, height: 380)
    }
}

// MARK: - General

private struct GeneralSettingsView: View {
    @State private var cleanupEnabled = SettingsStore.shared.cleanupEnabled
    @State private var restoreClipboard = SettingsStore.shared.restoreClipboard
    @State private var language = SettingsStore.shared.language ?? ""
    @State private var pasteDelay = Double(SettingsStore.shared.pasteRestoreDelayMs)

    var body: some View {
        Form {
            Section("Transcription") {
                Toggle("Clean up transcript with Claude Haiku", isOn: $cleanupEnabled)
                    .onChange(of: cleanupEnabled) { _, v in SettingsStore.shared.cleanupEnabled = v }
                Text("Fixes punctuation, capitalization, removes filler words. Adds ~300–500ms.")
                    .font(.caption).foregroundStyle(.secondary)

                TextField("Language hint (BCP-47, blank = auto)", text: $language)
                    .onSubmit { SettingsStore.shared.language = language.isEmpty ? nil : language }
            }
            Section("Clipboard") {
                Toggle("Restore previous clipboard after pasting", isOn: $restoreClipboard)
                    .onChange(of: restoreClipboard) { _, v in SettingsStore.shared.restoreClipboard = v }
                HStack {
                    Text("Restore delay")
                    Slider(value: $pasteDelay, in: 50...500, step: 25)
                        .onChange(of: pasteDelay) { _, v in SettingsStore.shared.pasteRestoreDelayMs = Int(v) }
                    Text("\(Int(pasteDelay)) ms").monospacedDigit().frame(width: 60, alignment: .trailing)
                }
                Text("Increase if pasting into Slack, Notion, or VS Code clobbers your clipboard.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - API Keys

private struct APIKeysView: View {
    @State private var groqKey = (try? KeychainStore.shared.get(KeychainStore.groqKeyTag)) ?? ""
    @State private var anthropicKey = (try? KeychainStore.shared.get(KeychainStore.anthropicKeyTag)) ?? ""
    @State private var savedFlash: String?

    var body: some View {
        Form {
            Section("Groq (transcription)") {
                SecureField("gsk_…", text: $groqKey)
                Text("Get a key at console.groq.com — used for whisper-large-v3-turbo.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Save Groq key") { save(KeychainStore.groqKeyTag, value: groqKey, label: "Groq") }
                    .disabled(groqKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Section("Anthropic (cleanup pass)") {
                SecureField("sk-ant-…", text: $anthropicKey)
                Text("Optional — cleanup is skipped silently if blank. Used for claude-haiku-4-5.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Save Anthropic key") { save(KeychainStore.anthropicKeyTag, value: anthropicKey, label: "Anthropic") }
                    .disabled(anthropicKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let savedFlash {
                Text(savedFlash).font(.caption).foregroundStyle(.green)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func save(_ tag: String, value: String, label: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try KeychainStore.shared.set(tag, value: trimmed)
            savedFlash = "\(label) key saved to Keychain."
        } catch {
            savedFlash = "Failed to save: \(error)"
        }
    }
}

// MARK: - Permissions tab

private struct PermissionsTabView: View {
    @ObservedObject var permissions: PermissionsManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Three permissions are required for system-wide dictation.")
                .font(.callout).foregroundStyle(.secondary)
            row("Microphone", status: permissions.microphone, pane: .microphone)
            row("Accessibility", status: permissions.accessibility, pane: .accessibility)
            row("Input Monitoring", status: permissions.inputMonitoring, pane: .inputMonitoring)
            Spacer()
            Text("After toggling Accessibility or Input Monitoring, relaunch Dictation.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding()
        .onAppear { permissions.startPolling() }
        .onDisappear { permissions.stopPolling() }
    }

    private func row(_ title: String, status: PermissionStatus, pane: PermissionsManager.SettingsPane) -> some View {
        HStack {
            Image(systemName: status.symbol)
                .foregroundStyle(status == .granted ? .green : .orange)
                .frame(width: 22)
            Text(title)
            Spacer()
            Button("Open Settings") { permissions.openSettings(pane) }
                .controlSize(.small)
        }
    }
}
