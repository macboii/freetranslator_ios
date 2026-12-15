import AVFoundation
import Speech
import os
import FTCore

/// Counts for the last session, logged and shown in Settings to diagnose "nothing was heard" on devices.
/// Numbers only: never the spoken text.
final class SpeechDiagnostics: Sendable {
    private let state = OSAllocatedUnfairLock(initialState: (buffers: 0, frames: 0, results: 0, rate: 0.0))
    func reset(rate: Double) { state.withLock { $0 = (0, 0, 0, rate) } }
    func buffer(frames: Int) { state.withLock { $0.buffers += 1; $0.frames += frames } }
    func result() { state.withLock { $0.results += 1 } }
    var summary: String {
        state.withLock { "mic \(Int($0.rate)) Hz · buffers \($0.buffers) · results \($0.results)" }
    }
}

/// iOS 26+: SpeechAnalyzer + SpeechTranscriber. Always on device; models come from the OS asset store.
@available(iOS 26, *)
@MainActor
final class AnalyzerSpeechRecognizer: SpeechRecognizing, DiagnosticReporting {
    var diagnosticSummary: String { diagnostics.summary }
    private let audioEngine = AVAudioEngine()
    private var inputContinuation: AsyncStream<MicBuffer>.Continuation?
    private var session: Task<Void, Never>?
    let diagnostics = SpeechDiagnostics()
    private static let log = Logger(subsystem: "com.appscape.translator", category: "speech")

    func availability(for language: Language) async -> SpeechAvailability {
        await Self.availability(identifier: SpeechLocale.identifier(for: language))
    }

    func prepare(_ language: Language) async throws {
        try await Self.install(identifier: SpeechLocale.identifier(for: language))
    }

    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error> {
        try await start(languages: [language])
    }

    /// One analyzer, one transcriber per language, fed the same microphone buffers.
    func start(languages: [Language]) async throws -> AsyncThrowingStream<Transcript, Error> {
        stop()
        let identifiers = languages.map(SpeechLocale.identifier(for:))
        guard !identifiers.isEmpty else { throw SpeechRecognitionError.unsupported }

        // The microphone starts before the model's audio format is looked up (up to a few seconds on
        // first use) and keeps its buffers until then, so the first words are never lost
        // (device report 2026-12-15: recordings missed their first seconds).
        let (raw, rawContinuation) = AsyncStream.makeStream(of: MicBuffer.self)
        self.inputContinuation = rawContinuation
        let hardware: AVAudioFormat
        do {
            try AudioSessionController.activate()
            let node = audioEngine.inputNode
            hardware = node.outputFormat(forBus: 0)
            diagnostics.reset(rate: hardware.sampleRate)
            guard hardware.sampleRate > 0 else { throw SpeechRecognitionError.audioUnavailable }
            node.installTap(onBus: 0, bufferSize: 4096, format: hardware, block: Self.tap(into: rawContinuation))
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            stop()
            throw SpeechRecognitionError.audioUnavailable
        }
        guard let format = await Self.audioFormat(identifiers: identifiers),
              let converter = AVAudioConverter(from: hardware, to: format) else {
            stop()
            throw SpeechRecognitionError.unsupported
        }

        let (inputs, inputContinuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let (output, outputContinuation) = AsyncThrowingStream.makeStream(of: Transcript.self, throwing: Error.self)
        let diagnostics = diagnostics
        let pump = MicConverter(converter: converter, target: format)
        session = Task {
            async let converted: Void = Self.convert(raw, with: pump, into: inputContinuation, diagnostics: diagnostics)
            await Self.transcribe(languages: languages, identifiers: identifiers, inputs: inputs,
                                  output: outputContinuation, diagnostics: diagnostics)
            await converted
            Self.log.info("analyzer session ended: \(diagnostics.summary, privacy: .public)")
        }
        return output
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        // Ending the input lets the analyzer finalize the last words before the output ends.
        inputContinuation?.finish()
        inputContinuation = nil
    }

    // MARK: Off the main actor: analyzer objects are not Sendable, so they live inside one call.

    @concurrent
    private nonisolated static func availability(identifier: String) async -> SpeechAvailability {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier))
        else { return .unsupported }
        let installed = await SpeechTranscriber.installedLocales
        return installed.contains { $0.identifier(.bcp47) == locale.identifier(.bcp47) } ? .ready : .needsDownload
    }

    @concurrent
    private nonisolated static func install(identifier: String) async throws {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            throw SpeechRecognitionError.unsupported
        }
        let transcriber = makeTranscriber(locale: locale)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    @concurrent
    private nonisolated static func audioFormat(identifiers: [String]) async -> AVAudioFormat? {
        var transcribers: [SpeechTranscriber] = []
        for identifier in identifiers {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
                return nil
            }
            transcribers.append(makeTranscriber(locale: locale))
        }
        return await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: transcribers)
    }

    @concurrent
    private nonisolated static func transcribe(languages: [Language], identifiers: [String],
                                               inputs: AsyncStream<AnalyzerInput>,
                                               output: AsyncThrowingStream<Transcript, Error>.Continuation,
                                               diagnostics: SpeechDiagnostics) async {
        var transcribers: [SpeechTranscriber] = []
        for identifier in identifiers {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
                output.finish(throwing: SpeechRecognitionError.unsupported)
                return
            }
            transcribers.append(makeTranscriber(locale: locale))
            _ = try? await AssetInventory.reserve(locale: locale)
        }
        let analyzer = SpeechAnalyzer(modules: transcribers)
        let chooser = LanguageChooser(languages: languages)
        let readers = transcribers.enumerated().map { index, transcriber in
            Task {
                for try await result in transcriber.results {
                    diagnostics.result()
                    let text = String(result.text.characters)
                    var sum = 0.0, count = 0
                    for run in result.text.runs {
                        if let confidence = run.transcriptionConfidence {
                            sum += confidence
                            count += 1
                        }
                    }
                    if let best = chooser.update(index, text: text, isFinal: result.isFinal,
                                                 confidence: count > 0 ? sum / Double(count) : nil,
                                                 start: result.range.start.seconds, end: result.range.end.seconds) {
                        output.yield(best)
                    }
                }
            }
        }
        do {
            // Returns when stop() ends the input; then the last words are finalized.
            if let last = try await analyzer.analyzeSequence(inputs) {
                try await analyzer.finalizeAndFinish(through: last)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            for reader in readers { try await reader.value }
            if languages.count > 1 { output.yield(chooser.flush()) }
            output.finish()
        } catch {
            readers.forEach { $0.cancel() }
            output.finish(throwing: error)
        }
    }

    private nonisolated static func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        // Fast results show words as they are spoken (live captions); final accuracy comes from the
        // finalized results and, for recordings, the second pass over the file.
        SpeechTranscriber(locale: locale, transcriptionOptions: [],
                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.transcriptionConfidence])
    }

    /// Copies microphone buffers on the audio thread; converting waits until the analyzer's format is known.
    private nonisolated static func tap(into continuation: AsyncStream<MicBuffer>.Continuation) -> AVAudioNodeTapBlock {
        { buffer, _ in
            guard let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return }
            copy.frameLength = buffer.frameLength
            let channels = Int(buffer.format.channelCount)
            if let source = buffer.floatChannelData, let target = copy.floatChannelData {
                for channel in 0..<(buffer.format.isInterleaved ? 1 : channels) {
                    let samples = Int(buffer.frameLength) * (buffer.format.isInterleaved ? channels : 1)
                    target[channel].update(from: source[channel], count: samples)
                }
            } else {
                return
            }
            continuation.yield(MicBuffer(buffer: copy))
        }
    }

    /// Converts the buffered microphone audio to the analyzer's format, in order, until the microphone stops.
    @concurrent
    private nonisolated static func convert(_ raw: AsyncStream<MicBuffer>, with pump: MicConverter,
                                            into continuation: AsyncStream<AnalyzerInput>.Continuation,
                                            diagnostics: SpeechDiagnostics) async {
        for await item in raw {
            if let converted = pump.convert(item.buffer) {
                diagnostics.buffer(frames: Int(converted.frameLength))
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
        continuation.finish()
    }
}

/// A copied microphone buffer handed from the audio thread to the converter; nothing else touches it.
private struct MicBuffer: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
}

/// The converter is only ever used by the one task that drains the microphone buffers.
private final class MicConverter: @unchecked Sendable {
    private let converter: AVAudioConverter
    private let target: AVAudioFormat
    /// Quiet speech (across the room, from another device) is brought up before recognition.
    private let level = AudioLevel.AutoGain()

    init(converter: AVAudioConverter, target: AVAudioFormat) {
        self.converter = converter
        self.target = target
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        level.process(buffer)
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up))
        guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var supplied = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if supplied {
                status.pointee = AVAudioConverterInputStatus.noDataNow
                return nil
            }
            supplied = true
            status.pointee = AVAudioConverterInputStatus.haveData
            return buffer
        }
        return error == nil && converted.frameLength > 0 ? converted : nil
    }
}
