import Combine
import Foundation

/// Single source of truth for UI-facing app state.
/// State machine + audio recorder write into this on the main queue;
/// HUD/Settings/SwiftUI views read from it.
@MainActor
final class AppStateModel: ObservableObject {
    enum HUDState: Equatable {
        case idle
        case listening
        case transcribing
        case cleaning
        case injecting
        case success
        case error(String)
    }

    @Published var hud: HUDState = .idle
    @Published var audioLevel: Float = 0  // 0…1 (RMS, smoothed)

    static let shared = AppStateModel()

    private init() {}

    func ingest(_ state: DictationState) {
        switch state {
        case .idle:
            // Soften the transition: if we were finishing, briefly show success then idle.
            if case .injecting = hud {
                hud = .success
                Task {
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    if case .success = hud { hud = .idle }
                }
            } else {
                hud = .idle
            }
            audioLevel = 0
        case .recording:
            hud = .listening
        case .transcribing:
            hud = .transcribing
        case .cleaning:
            hud = .cleaning
        case .injecting:
            hud = .injecting
        case .error(let message, _):
            hud = .error(message)
            Task {
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                if case .error = hud { hud = .idle }
            }
        }
    }

    func setLevel(_ rms: Float) {
        // Light exponential smoothing for nicer waveform animation.
        audioLevel = audioLevel * 0.4 + rms * 0.6
    }
}
