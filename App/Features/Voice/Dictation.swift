import Foundation
import FTCore

/// One listening session: live transcript, automatic end after silence, single completion callback.
/// Shared by voice input on the translate screen (F3) and conversation mode (F4).
@MainActor
@Observable
final class Dictation {
    enum State: Equatable {
        case idle
        case starting
        case listening
        case downloading
    }

    enum Failure: Equatable {
        case permissionDenied
        case unsupported
        case needsNetwork
        case audio
        /// Listening worked but nothing was recognized before the start window ran out.
        case noSpeech
        /// The recognizer failed; the code helps diagnose device-specific problems.
        case recognizer(String)
    }

    private(set) var state: State = .idle
    private(set) var text = ""
    private(set) var failure: Failure?
    private(set) var language: Language?

    var silenceTimeout: Duration
    /// How long to wait for the first words. People take a moment to start talking after tapping.
    var startTimeout: Duration

    private let recognizer: any SpeechRecognizing
    private let requestPermission: () async -> Bool
    @ObservationIgnored private var onFinish: ((String) -> Void)?
    /// Called whenever a session ends normally, heard or not; continuous transcription restarts from here.
    @ObservationIgnored private var onEnd: (() -> Void)?
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var silenceTask: Task<Void, Never>?

    init(recognizer: any SpeechRecognizing,
         silenceTimeout: Duration = .milliseconds(1500),
         startTimeout: Duration = .seconds(5),
         requestPermission: @escaping () async -> Bool = SpeechPermissions.request) {
        self.recognizer = recognizer
        self.silenceTimeout = silenceTimeout
        self.startTimeout = startTimeout
        self.requestPermission = requestPermission
    }

    var isActive: Bool { state != .idle }

    func availability(for language: Language) async -> SpeechAvailability {
        await recognizer.availability(for: language)
    }

    /// Starts listening. `onFinish` gets the final text once, unless cancelled or nothing was heard.
    func start(language: Language, onEnd: (() -> Void)? = nil, onFinish: @escaping (String) -> Void) {
        cancel()
        self.language = language
        self.onFinish = onFinish
        self.onEnd = onEnd
        text = ""
        failure = nil
        state = .starting
        listenTask = Task { await run(language) }
    }

    /// Ends listening and delivers what was heard.
    func stop() {
        guard isActive else { return }
        recognizer.stop()
        finish()
    }

    /// Ends listening without delivering anything.
    func cancel() {
        onFinish = nil
        onEnd = nil
        recognizer.stop()
        listenTask?.cancel()
        silenceTask?.cancel()
        state = .idle
    }

    func clearFailure() {
        failure = nil
    }

    private func run(_ language: Language) async {
        guard await requestPermission() else {
            fail(.permissionDenied)
            return
        }
        switch await recognizer.availability(for: language) {
        case .unsupported:
            fail(.unsupported)
            return
        case .needsDownload:
            state = .downloading
            do {
                try await recognizer.prepare(language)
            } catch {
                fail(.needsNetwork)
                return
            }
        case .ready:
            break
        }
        guard !Task.isCancelled else { return }

        do {
            let stream = try await recognizer.start(language: language)
            guard !Task.isCancelled else { return }
            state = .listening
            // Before the first words only the longer start window applies; after that, a short pause ends it.
            armSilenceTimer(startTimeout)
            for try await transcript in stream {
                guard !Task.isCancelled else { return }
                text = transcript
                if !transcript.trimmingCharacters(in: .whitespaces).isEmpty {
                    armSilenceTimer(silenceTimeout)
                }
            }
            finish()
        } catch SpeechRecognitionError.unsupported {
            fail(.unsupported)
        } catch SpeechRecognitionError.audioUnavailable {
            fail(.audio)
        } catch {
            if text.isEmpty {
                let ns = error as NSError
                fail(.recognizer("\(ns.domain) \(ns.code)"))
            } else {
                finish()
            }
        }
    }

    private func armSilenceTimer(_ timeout: Duration) {
        silenceTask?.cancel()
        silenceTask = Task {
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    private func finish() {
        silenceTask?.cancel()
        listenTask?.cancel()
        recognizer.stop()
        state = .idle
        let callback = onFinish
        let ended = onEnd
        onFinish = nil
        onEnd = nil
        let final = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !final.isEmpty {
            callback?(final)
        } else if ended == nil, callback != nil {
            // One-shot listening (not continuous recording) that heard nothing.
            failure = .noSpeech
        }
        ended?()
    }

    private func fail(_ reason: Failure) {
        silenceTask?.cancel()
        recognizer.stop()
        onFinish = nil
        onEnd = nil
        failure = reason
        state = .idle
    }
}
