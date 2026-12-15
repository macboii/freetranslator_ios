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
    }

    private(set) var state: State = .idle
    private(set) var text = ""
    private(set) var failure: Failure?
    private(set) var language: Language?

    var silenceTimeout: Duration

    private let recognizer: any SpeechRecognizing
    private let requestPermission: () async -> Bool
    @ObservationIgnored private var onFinish: ((String) -> Void)?
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var silenceTask: Task<Void, Never>?

    init(recognizer: any SpeechRecognizing,
         silenceTimeout: Duration = .milliseconds(1500),
         requestPermission: @escaping () async -> Bool = SpeechPermissions.request) {
        self.recognizer = recognizer
        self.silenceTimeout = silenceTimeout
        self.requestPermission = requestPermission
    }

    var isActive: Bool { state != .idle }

    func availability(for language: Language) async -> SpeechAvailability {
        await recognizer.availability(for: language)
    }

    /// Starts listening. `onFinish` gets the final text once, unless cancelled or nothing was heard.
    func start(language: Language, onFinish: @escaping (String) -> Void) {
        cancel()
        self.language = language
        self.onFinish = onFinish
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
            armSilenceTimer()
            for try await transcript in stream {
                guard !Task.isCancelled else { return }
                text = transcript
                armSilenceTimer()
            }
            finish()
        } catch SpeechRecognitionError.unsupported {
            fail(.unsupported)
        } catch {
            if text.isEmpty { fail(.audio) } else { finish() }
        }
    }

    private func armSilenceTimer() {
        silenceTask?.cancel()
        let timeout = silenceTimeout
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
        onFinish = nil
        let final = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !final.isEmpty { callback?(final) }
    }

    private func fail(_ reason: Failure) {
        silenceTask?.cancel()
        recognizer.stop()
        onFinish = nil
        failure = reason
        state = .idle
    }
}
