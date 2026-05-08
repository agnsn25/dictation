import SwiftUI

struct HUDView: View {
    @ObservedObject var state: AppStateModel

    var body: some View {
        Group {
            switch state.hud {
            case .idle:
                EmptyView()
            case .listening:
                pill {
                    Circle()
                        .fill(.red)
                        .frame(width: 8, height: 8)
                    Waveform(level: state.audioLevel)
                        .frame(height: 18)
                    Text("Listening")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            case .transcribing:
                pill {
                    ProgressView()
                        .controlSize(.small)
                        .progressViewStyle(.circular)
                        .tint(.white)
                    Text("Transcribing")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            case .cleaning:
                pill {
                    ProgressView()
                        .controlSize(.small)
                        .progressViewStyle(.circular)
                        .tint(.white)
                    Text("Cleaning up")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            case .injecting:
                pill {
                    Image(systemName: "text.cursor")
                        .foregroundStyle(.white.opacity(0.9))
                    Text("Pasting")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            case .success:
                pill {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Done")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                }
            case .error(let message):
                pill {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: state.hud)
    }

    @ViewBuilder
    private func pill<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.black.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 14, x: 0, y: 4)
    }
}

private struct Waveform: View {
    var level: Float

    private let barCount = 7

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<barCount, id: \.self) { i in
                Capsule()
                    .fill(.white)
                    .frame(width: 2.5, height: barHeight(for: i))
                    .animation(.easeOut(duration: 0.08), value: level)
            }
        }
        .frame(width: 38, alignment: .center)
    }

    private func barHeight(for index: Int) -> CGFloat {
        let phase = sin(Double(level) * 8 + Double(index) * 0.6)
        let envelope: Double = 0.5 + 0.5 * abs(phase)
        let raw = Double(level) * 22.0 * envelope
        return max(3, CGFloat(raw))
    }
}
