import Foundation

enum DictationState: CustomStringConvertible {
    case idle
    case recording(startedAt: Date)
    case transcribing(task: Task<Void, Never>)
    case cleaning(task: Task<Void, Never>)
    case injecting
    case error(message: String, until: Date)

    var description: String {
        switch self {
        case .idle: return "idle"
        case .recording: return "recording"
        case .transcribing: return "transcribing"
        case .cleaning: return "cleaning"
        case .injecting: return "injecting"
        case .error(let m, _): return "error(\(m))"
        }
    }
}

enum DictationEvent {
    case hotkeyPressed
    case hotkeyReleased
    case cancel
}

actor DictationStateMachine {
    private var state: DictationState = .idle
    private let recorder: AudioRecorder
    private let groq: GroqClient
    private let cleanup: ClaudeCleanupClient
    private let injector: TextInjector
    private let onStateChange: (DictationState) -> Void

    private static let minRecordingDuration: TimeInterval = 0.25

    init(recorder: AudioRecorder,
         groq: GroqClient,
         cleanup: ClaudeCleanupClient,
         injector: TextInjector,
         onStateChange: @escaping (DictationState) -> Void) {
        self.recorder = recorder
        self.groq = groq
        self.cleanup = cleanup
        self.injector = injector
        self.onStateChange = onStateChange
    }

    func process(_ event: DictationEvent) async {
        switch (state, event) {
        case (.idle, .hotkeyPressed):
            await startRecording()

        case (.recording(let startedAt), .hotkeyReleased):
            let duration = Date().timeIntervalSince(startedAt)
            await stopAndProcess(duration: duration)

        case (.recording, .hotkeyPressed):
            // Already recording — ignore double-press.
            break

        case (.transcribing(let task), .hotkeyPressed),
             (.cleaning(let task), .hotkeyPressed):
            // User wants to start a fresh dictation; cancel in-flight work.
            task.cancel()
            await startRecording()

        case (.injecting, _):
            // Don't interrupt paste; queue gets dropped, which is fine for v1.
            break

        case (.error, _):
            transition(to: .idle)
            await process(event)

        case (_, .cancel):
            await cancelEverything()

        case (.idle, .hotkeyReleased):
            // Stale release event (e.g., we ignored the press for being too short).
            break

        default:
            break
        }
    }

    private func startRecording() async {
        do {
            try recorder.start()
            transition(to: .recording(startedAt: Date()))
        } catch {
            transition(to: .error(message: "mic: \(error.localizedDescription)", until: Date().addingTimeInterval(2)))
        }
    }

    private func stopAndProcess(duration: TimeInterval) async {
        let audioData = recorder.stop()

        guard duration >= Self.minRecordingDuration, let data = audioData, !data.isEmpty else {
            log("Discarded short tap (\(String(format: "%.2f", duration))s)")
            transition(to: .idle)
            return
        }

        let task = Task { [groq, cleanup, injector] in
            do {
                let language = SettingsStore.shared.language
                let raw = try await groq.transcribe(wavData: data, language: language)
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    self.transition(to: .idle)
                    return
                }
                try Task.checkCancellation()

                // Cleanup pass (skip if disabled or no key configured).
                var finalText = trimmed
                if SettingsStore.shared.cleanupEnabled {
                    self.markCleaning()
                    do {
                        finalText = try await cleanup.cleanup(raw: trimmed)
                        try Task.checkCancellation()
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch ClaudeError.missingAPIKey {
                        // No key — just inject the raw transcript silently.
                        log("No Anthropic key set; skipping cleanup.")
                        finalText = trimmed
                    } catch {
                        log("Cleanup failed (\(error)); falling back to raw transcript.")
                        finalText = trimmed
                    }
                }

                self.transition(to: .injecting)
                try injector.inject(text: finalText)
                self.transition(to: .idle)
            } catch is CancellationError {
                log("Pipeline cancelled.")
                self.transition(to: .idle)
            } catch {
                log("Pipeline failed: \(error)")
                self.transition(to: .error(message: error.localizedDescription, until: Date().addingTimeInterval(2)))
            }
        }
        transition(to: .transcribing(task: task))
    }

    private func markCleaning() {
        // Promote the running pipeline task into the .cleaning state so a hotkey
        // press during this phase still cancels via the same `task.cancel()` path.
        if case .transcribing(let task) = state {
            transition(to: .cleaning(task: task))
        }
    }

    private func cancelEverything() async {
        switch state {
        case .transcribing(let task), .cleaning(let task):
            task.cancel()
        case .recording:
            _ = recorder.stop()
        default:
            break
        }
        transition(to: .idle)
    }

    private func transition(to newState: DictationState) {
        state = newState
        onStateChange(newState)
    }
}
