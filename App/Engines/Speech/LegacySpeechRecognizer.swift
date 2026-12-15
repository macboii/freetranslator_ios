import AVFoundation
import Speech
import FTCore

/// iOS 18–25: SFSpeechRecognizer, on-device only (`requiresOnDeviceRecognition`).
@MainActor
final class LegacySpeechRecognizer: SpeechRecognizing {
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func availability(for language: Language) async -> SpeechAvailability {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: SpeechLocale.identifier(for: language))),
              recognizer.supportsOnDeviceRecognition else { return .unsupported }
        return .ready
    }

    func prepare(_ language: Language) async throws {}

    func start(language: Language) async throws -> AsyncThrowingStream<Transcript, Error> {
        stop()
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: SpeechLocale.identifier(for: language))),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw SpeechRecognitionError.unsupported
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        // Never send audio to a server; unsupported languages are hidden instead.
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        self.request = request

        do {
            try AudioSessionController.activate()
            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { throw SpeechRecognitionError.audioUnavailable }
            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(appendingTo: request))
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            stop()
            throw SpeechRecognitionError.audioUnavailable
        }

        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Transcript.self, throwing: Error.self)
        task = recognizer.recognitionTask(with: request, resultHandler: Self.handler(continuation))
        return stream
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        request = nil
        task?.finish()
        task = nil
    }

    // Audio and recognition callbacks run on background queues, so they are built outside the main actor.

    private nonisolated static func tap(appendingTo request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
        // The request is appended to from the audio thread only, as Apple's sample code does.
        nonisolated(unsafe) let request = request
        return { buffer, _ in request.append(buffer) }
    }

    private nonisolated static func handler(
        _ continuation: AsyncThrowingStream<Transcript, Error>.Continuation
    ) -> @Sendable (SFSpeechRecognitionResult?, Error?) -> Void {
        { result, error in
            if let result {
                // The older recognizer may revise any word until the very end.
                let text = result.bestTranscription.formattedString
                continuation.yield(result.isFinal ? Transcript(finalized: text, volatile: "") : Transcript(volatile: text))
                if result.isFinal { continuation.finish() }
            } else if error != nil {
                // Cancellation after stop() also lands here; the consumer keeps the text it has.
                continuation.finish()
            }
        }
    }
}
