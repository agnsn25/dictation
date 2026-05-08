import AVFoundation
import Foundation

enum AudioRecorderError: Error, CustomStringConvertible {
    case engineSetupFailed(String)
    case formatConversionFailed

    var description: String {
        switch self {
        case .engineSetupFailed(let m): return "AVAudioEngine setup failed: \(m)"
        case .formatConversionFailed: return "Format conversion failed"
        }
    }
}

/// Captures mic audio into an in-memory 16kHz mono PCM buffer and emits a WAV file on stop.
final class AudioRecorder {
    /// Optional callback invoked from a background queue with normalized RMS (0…1)
    /// per audio buffer. Used by the HUD to draw a waveform.
    var onLevel: ((Float) -> Void)?

    private let engine = AVAudioEngine()
    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var pcmSamples: [Int16] = []
    private let queue = DispatchQueue(label: "com.adharsh.Dictation.AudioRecorder")
    private var isRunning = false

    init() {
        targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        )!
    }

    func start() throws {
        try queue.sync {
            guard !isRunning else { return }
            pcmSamples.removeAll(keepingCapacity: true)

            let input = engine.inputNode
            let inputFormat = input.outputFormat(forBus: 0)

            guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
                throw AudioRecorderError.formatConversionFailed
            }
            self.converter = converter

            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
                self?.appendBuffer(buffer)
            }

            engine.prepare()
            do {
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                throw AudioRecorderError.engineSetupFailed(error.localizedDescription)
            }
            isRunning = true
        }
    }

    /// Stops recording and returns a WAV-encoded `Data` blob (or nil if nothing captured).
    func stop() -> Data? {
        queue.sync {
            guard isRunning else { return nil }
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            isRunning = false
            guard !pcmSamples.isEmpty else { return nil }
            return makeWAV(samples: pcmSamples, sampleRate: 16_000)
        }
    }

    // MARK: - Private

    private func appendBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let outputCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 1)
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputCapacity) else { return }

        var error: NSError?
        var consumed = false
        let status = converter.convert(to: output, error: &error) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, output.frameLength > 0 else { return }
        guard let channelData = output.int16ChannelData?.pointee else { return }
        let count = Int(output.frameLength)

        // Copy out of the unsafe pointer before crossing the queue boundary.
        let pcm = Array(UnsafeBufferPointer(start: channelData, count: count))

        // Compute RMS in 0…1 for the HUD waveform. Int16 max = 32767.
        if let onLevel {
            var sumSq: Double = 0
            for sample in pcm {
                let normalized = Double(sample) / 32767.0
                sumSq += normalized * normalized
            }
            let rms = Float(sqrt(sumSq / Double(max(pcm.count, 1))))
            onLevel(rms)
        }

        queue.async { [weak self] in
            self?.pcmSamples.append(contentsOf: pcm)
        }
    }

    /// Build a minimal canonical WAV (RIFF/PCM 16-bit) blob.
    private func makeWAV(samples: [Int16], sampleRate: Int) -> Data {
        let bitsPerSample = 16
        let channels = 1
        let byteRate = sampleRate * channels * bitsPerSample / 8
        let blockAlign = channels * bitsPerSample / 8
        let dataSize = samples.count * MemoryLayout<Int16>.size
        let chunkSize = 36 + dataSize

        var data = Data()
        data.append(contentsOf: Array("RIFF".utf8))
        data.appendLE(UInt32(chunkSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        data.appendLE(UInt32(16)) // fmt chunk size
        data.appendLE(UInt16(1))  // PCM
        data.appendLE(UInt16(channels))
        data.appendLE(UInt32(sampleRate))
        data.appendLE(UInt32(byteRate))
        data.appendLE(UInt16(blockAlign))
        data.appendLE(UInt16(bitsPerSample))
        data.append(contentsOf: Array("data".utf8))
        data.appendLE(UInt32(dataSize))
        samples.withUnsafeBufferPointer { ptr in
            data.append(UnsafeBufferPointer(start: ptr.baseAddress, count: ptr.count))
        }
        return data
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
    mutating func appendLE(_ value: UInt32) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
    mutating func append(_ buffer: UnsafeBufferPointer<Int16>) {
        buffer.withMemoryRebound(to: UInt8.self) { bytes in
            append(bytes.baseAddress!, count: buffer.count * 2)
        }
    }
}
