import AVFoundation
import Speech
import FTCore

/// iOS 26+: SpeechAnalyzer + SpeechTranscriber. Always on device; models come from the OS asset store.
@available(iOS 26, *)
@MainActor
final class AnalyzerSpeechRecognizer: SpeechRecognizing {
    private let audioEngine = AVAudioEngine()
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var session: Task<Void, Never>?

    func availability(for language: Language) async -> SpeechAvailability {
        await Self.availability(identifier: SpeechLocale.identifier(for: language))
    }

    func prepare(_ language: Language) async throws {
        try await Self.install(identifier: SpeechLocale.identifier(for: language))
    }

    func start(language: Language) async throws -> AsyncThrowingStream<String, Error> {
        stop()
        let identifier = SpeechLocale.identifier(for: language)
        guard let format = await Self.audioFormat(identifier: identifier) else {
            throw SpeechRecognitionError.unsupported
        }

        let (inputs, inputContinuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.inputContinuation = inputContinuation
        do {
            try AudioSessionController.activate()
            let node = audioEngine.inputNode
            let hardware = node.outputFormat(forBus: 0)
            guard hardware.sampleRate > 0,
                  let tap = Self.tap(from: hardware, to: format, into: inputContinuation) else {
                throw SpeechRecognitionError.audioUnavailable
            }
            node.installTap(onBus: 0, bufferSize: 4096, format: hardware, block: tap)
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            stop()
            throw SpeechRecognitionError.audioUnavailable
        }

        let (output, outputContinuation) = AsyncThrowingStream.makeStream(of: String.self, throwing: Error.self)
        session = Task {
            await Self.transcribe(identifier: identifier, inputs: inputs, output: outputContinuation)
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
    private nonisolated static func audioFormat(identifier: String) async -> AVAudioFormat? {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            return nil
        }
        return await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [makeTranscriber(locale: locale)])
    }

    @concurrent
    private nonisolated static func transcribe(identifier: String,
                                               inputs: AsyncStream<AnalyzerInput>,
                                               output: AsyncThrowingStream<String, Error>.Continuation) async {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            output.finish(throwing: SpeechRecognitionError.unsupported)
            return
        }
        let transcriber = makeTranscriber(locale: locale)
        _ = try? await AssetInventory.reserve(locale: locale)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let reader = Task {
            var finalized = ""
            for try await result in transcriber.results {
                let text = String(result.text.characters)
                if result.isFinal {
                    finalized += finalized.isEmpty ? text : " " + text
                    output.yield(finalized)
                } else {
                    output.yield(finalized.isEmpty ? text : finalized + " " + text)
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
            try await reader.value
            output.finish()
        } catch {
            reader.cancel()
            output.finish(throwing: error)
        }
    }

    private nonisolated static func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, transcriptionOptions: [],
                          reportingOptions: [.volatileResults], attributeOptions: [])
    }

    /// Converts microphone buffers to the analyzer's format on the audio thread.
    private nonisolated static func tap(from source: AVAudioFormat, to target: AVAudioFormat,
                                        into continuation: AsyncStream<AnalyzerInput>.Continuation) -> AVAudioNodeTapBlock? {
        guard let converter = AVAudioConverter(from: source, to: target) else { return nil }
        return { buffer, _ in
            let ratio = target.sampleRate / buffer.format.sampleRate
            let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up))
            guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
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
            if error == nil, converted.frameLength > 0 {
                continuation.yield(AnalyzerInput(buffer: converted))
            }
        }
    }
}
