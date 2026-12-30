import Foundation
@preconcurrency import AVFoundation
import Accelerate

// MARK: - Live 16kHz Mono PCM Microphone Capture + Audio File Decoder

public final class AudioCaptureService: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    private var isRunning = false
    private var smoothedLevel: Double = 0

    public init() {}

    public static func requestMicrophonePermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    public func start(
        onPCM: @escaping @Sendable ([Float]) -> Void,
        onLevel: @escaping @Sendable (Double) -> Void
    ) throws {
        stop()

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0 && inputFormat.channelCount > 0 else {
            throw NSError(domain: "AvaAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "No active microphone input device found."])
        }

        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw NSError(domain: "AvaAudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not initialize 16 kHz audio converter."])
        }

        let ratio = targetFormat.sampleRate / inputFormat.sampleRate
        smoothedLevel = 0

        inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
            guard let outBuffer = AVAudioPCMBuffer(pcmFormat: self.targetFormat, frameCapacity: outCapacity) else { return }

            var error: NSError?
            var didSupply = false
            converter.convert(to: outBuffer, error: &error) { _, outStatus in
                if didSupply {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                didSupply = true
                outStatus.pointee = .haveData
                return buffer
            }

            guard error == nil, outBuffer.frameLength > 0, let channelData = outBuffer.floatChannelData?[0] else { return }
            let count = Int(outBuffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: channelData, count: count))

            // Smooth RMS energy for the calm Liquid Glass Voice Orb
            var rms: Float = 0
            vDSP_rmsqv(channelData, 1, &rms, vDSP_Length(count))
            // Map dB range [-52 dB .. -8 dB] -> [0.0 .. 1.0]
            let db = 20.0 * log10(max(Double(rms), 1e-6))
            let normalized = max(0.0, min(1.0, (db + 50.0) / 40.0))
            let alpha = normalized > self.smoothedLevel ? 0.34 : 0.14
            self.smoothedLevel = self.smoothedLevel + (normalized - self.smoothedLevel) * alpha

            onLevel(self.smoothedLevel)
            onPCM(samples)
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    public func stop() {
        if isRunning {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            isRunning = false
        }
        smoothedLevel = 0
    }

    /// Decodes any macOS-supported audio/video file (.m4a, .mp3, .wav, .flac, .aiff, .mp4, .mov, .caf)
    /// into 16 kHz mono Float32 PCM in [-1, 1].
    public static func decodeAudioFileTo16kMono(url: URL) async throws -> [Float] {
        try await Task.detached(priority: .userInitiated) {
            let asset = AVURLAsset(url: url)
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            guard let audioTrack = tracks.first else {
                throw NSError(domain: "AvaAudioDecode", code: 1, userInfo: [NSLocalizedDescriptionKey: "No audio track found in \(url.lastPathComponent)."])
            }

            let reader = try AVAssetReader(asset: asset)
            let outputSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]

            let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else {
                throw NSError(domain: "AvaAudioDecode", code: 2, userInfo: [NSLocalizedDescriptionKey: "Cannot decode audio format of \(url.lastPathComponent)."])
            }
            reader.add(output)
            guard reader.startReading() else {
                throw reader.error ?? NSError(domain: "AvaAudioDecode", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to start reading audio file."])
            }

            var result: [Float] = []
            result.reserveCapacity(16_000 * 30)

            while let sampleBuffer = output.copyNextSampleBuffer() {
                guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
                var length = 0
                var dataPtr: UnsafeMutablePointer<Int8>?
                let status = CMBlockBufferGetDataPointer(blockBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPtr)
                if status == kCMBlockBufferNoErr, let dataPtr, length > 0 {
                    let floatCount = length / MemoryLayout<Float>.size
                    dataPtr.withMemoryRebound(to: Float.self, capacity: floatCount) { floatPtr in
                        result.append(contentsOf: UnsafeBufferPointer(start: floatPtr, count: floatCount))
                    }
                }
            }

            if reader.status == .failed {
                throw reader.error ?? NSError(domain: "AvaAudioDecode", code: 4, userInfo: [NSLocalizedDescriptionKey: "Audio decoding failed."])
            }
            return result
        }.value
    }
}
