import AVFoundation

/// Quiet audio (a speaker across the room, a video playing on another device) is transcribed badly:
/// device recording 2026-12-15 peaked at 4% of full scale and came out garbled; the same audio made
/// 20× louder was transcribed almost word for word. Both the live microphone and the second pass
/// bring speech up to a normal level first.
nonisolated enum AudioLevel {
    /// Most a quiet recording is amplified (+26 dB); beyond this mostly noise comes up.
    static let maxGain: Float = 20
    /// Loudest sample after amplifying.
    static let targetPeak: Float = 0.9

    /// Gain that brings `peak` to the target level, or 1 when the audio is already loud enough.
    static func gain(forPeak peak: Float) -> Float {
        guard peak > 0 else { return 1 }
        let gain = min(maxGain, targetPeak / peak)
        return gain >= 1.5 ? gain : 1
    }

    /// A louder copy of a quiet recording in the temporary folder, or nil when it is loud enough.
    /// The caller deletes the copy.
    static func normalizedCopy(of url: URL) throws -> URL? {
        let input = try AVAudioFile(forReading: url)
        let format = input.processingFormat
        let chunk: AVAudioFrameCount = 32_768
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return nil }

        var peak: Float = 0
        while input.framePosition < input.length {
            try input.read(into: buffer, frameCount: chunk)
            guard buffer.frameLength > 0 else { break }
            peak = max(peak, Self.peak(of: buffer))
        }
        let gain = gain(forPeak: peak)
        guard gain > 1 else { return nil }

        let output = URL.temporaryDirectory.appending(path: "normalized-\(UUID().uuidString).caf")
        let writer = try AVAudioFile(forWriting: output, settings: format.settings,
                                     commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        input.framePosition = 0
        while input.framePosition < input.length {
            try input.read(into: buffer, frameCount: chunk)
            guard buffer.frameLength > 0 else { break }
            apply(gain, to: buffer)
            try writer.write(from: buffer)
        }
        return output
    }

    static func peak(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channels = buffer.floatChannelData else { return 0 }
        var peak: Float = 0
        for channel in 0..<samplesLayout(buffer).channels {
            let samples = channels[channel]
            for i in 0..<samplesLayout(buffer).count { peak = max(peak, abs(samples[i])) }
        }
        return peak
    }

    static func apply(_ gain: Float, to buffer: AVAudioPCMBuffer) {
        guard gain != 1, let channels = buffer.floatChannelData else { return }
        for channel in 0..<samplesLayout(buffer).channels {
            let samples = channels[channel]
            for i in 0..<samplesLayout(buffer).count { samples[i] = max(-1, min(1, samples[i] * gain)) }
        }
    }

    /// Interleaved buffers keep every sample behind the first pointer.
    private static func samplesLayout(_ buffer: AVAudioPCMBuffer) -> (channels: Int, count: Int) {
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        return buffer.format.isInterleaved ? (1, frames * channels) : (channels, frames)
    }

    /// Live microphone: follows the recent loudness and amplifies quiet speech, without pumping up
    /// between words (the level it follows falls slowly).
    final class AutoGain {
        /// Recent peak, falling by half about every 10 seconds of quiet.
        private var envelope: Float = 0.25
        private var gain: Float = 1
        private let decay: Float = 0.993
        /// Below this the input is treated as silence and does not raise the gain further.
        private let floor: Float = 0.004

        func process(_ buffer: AVAudioPCMBuffer) {
            let peak = AudioLevel.peak(of: buffer)
            envelope = max(peak, envelope * decay, floor)
            let wanted = AudioLevel.gain(forPeak: envelope)
            // Down at once (never clip a sudden loud word), up gently.
            gain = wanted < gain ? wanted : gain + (wanted - gain) * 0.1
            AudioLevel.apply(gain, to: buffer)
        }
    }
}
