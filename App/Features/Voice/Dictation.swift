import Foundation
import UIKit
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

    /// How a one-shot session ends (user decision 2026-12-15).
    enum Ending: Equatable {
        /// A pause ends it. Conversation mode: people take turns.
        case onSilence
        /// Only Stop ends it, so pauses while thinking never cut the user off. Pauses do not end it;
        /// `startTimeout` (30 s) still ends a session where nothing at all was said.
        case manual
    }

    private(set) var state: State = .idle
    let ending: Ending
    /// When listening began, for the elapsed time next to the Stop button.
    private(set) var listeningSince: Date?
    private(set) var text = ""
    /// The settled part of `text` (no later revisions); sentence splitting uses only this.
    private(set) var finalizedText = ""
    private(set) var failure: Failure?
    private(set) var language: Language?
    /// Languages the speaker may switch to (device language, recent ones, English). When set and the
    /// speech is clearly in one of them, listening restarts in that language (`switchedFrom` is set).
    var autoLanguageCandidates: [Language] = []
    /// Listen in these languages at once and keep the one that fits (auto detect on the translate
    /// screen and word lookup). Empty: one language.
    var simultaneousLanguages: [Language] = []
    /// The language listening started in, if it was switched automatically; for "switched · undo".
    private(set) var switchedFrom: Language?
    @ObservationIgnored private var requestedLanguage: Language?
    @ObservationIgnored private var languageChecked = false
    /// True when the last continuous session ended because the recognizer failed.
    private(set) var lastEndedWithError = false
    /// How many times in a row the same failure happened; the alert then leads with "switch method".
    private(set) var failureStreak = 0
    @ObservationIgnored private var lastFailure: Failure?
    var recognizerName: String { SpeechRecognizerFactory.describe(recognizer) }

    var silenceTimeout: Duration
    /// How long to wait for the first words. People take a moment to start talking after tapping.
    var startTimeout: Duration
    /// Longest wait for final words after stopping.
    var finalizeGrace: Duration = .milliseconds(1500)

    private let recognizer: any SpeechRecognizing
    private let requestPermission: () async -> Bool
    @ObservationIgnored private var onFinish: ((String) -> Void)?
    /// Called whenever a session ends normally, heard or not; continuous transcription restarts from here.
    @ObservationIgnored private var onEnd: (() -> Void)?
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var silenceTask: Task<Void, Never>?
    @ObservationIgnored private var stopRequested = false
    @ObservationIgnored private var backgroundObserver: NSObjectProtocol?
    /// A recognizer that ends by itself mid-session (the older one stops after about a minute) is
    /// restarted and the new words are appended, up to this many times.
    static let maxRestarts = 20

    init(recognizer: any SpeechRecognizing,
         ending: Ending = .onSilence,
         silenceTimeout: Duration = .milliseconds(1500),
         startTimeout: Duration? = nil,
         requestPermission: @escaping () async -> Bool = SpeechPermissions.request) {
        self.recognizer = recognizer
        self.ending = ending
        self.silenceTimeout = silenceTimeout
        self.startTimeout = startTimeout ?? (ending == .manual ? .seconds(30) : .seconds(5))
        self.requestPermission = requestPermission
        if ending == .manual {
            // Leaving the app (or locking the screen) ends a manual session with what was heard.
            backgroundObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
        }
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
        (recognizer as? FallbackSpeechRecognizer)?.countsSilence = onEnd == nil
        lastEndedWithError = false
        stopRequested = false
        switchedFrom = nil
        requestedLanguage = nil
        languageChecked = false
        text = ""
        finalizedText = ""
        failure = nil
        state = .starting
        listenTask = Task { await run(language) }
    }

    /// Ends listening and delivers what was heard. The recognizer gets a moment to finalize the last
    /// words (SpeechAnalyzer delivers them after the input ends); the stream ending calls `finish()`.
    func stop() {
        guard isActive else { return }
        stopRequested = true
        recognizer.stop()
        guard state == .listening, finalizeGrace > .zero else {
            finish()
            return
        }
        silenceTask?.cancel()
        silenceTask = Task {
            try? await Task.sleep(for: finalizeGrace)
            guard !Task.isCancelled, isActive else { return }
            finish()
        }
    }

    /// Ends listening without delivering anything.
    func cancel() {
        onFinish = nil
        onEnd = nil
        recognizer.stop()
        listenTask?.cancel()
        silenceTask?.cancel()
        state = .idle
        listeningSince = nil
    }

    func clearFailure() {
        failure = nil
    }

    /// Downloads the on-device speech model for the last language (the alert's "Download").
    func downloadModel(for language: Language? = nil) async -> Bool {
        guard let language = language ?? self.language else { return false }
        do {
            try await recognizer.prepare(language)
            return true
        } catch {
            return false
        }
    }

    private func record(_ reason: Failure?) {
        if let reason {
            failureStreak = reason == lastFailure ? failureStreak + 1 : 1
        } else {
            failureStreak = 0
        }
        lastFailure = reason
        failure = reason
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
            var committed = ""
            var restarts = 0
            var current = language
            while true {
                let together = simultaneousLanguages.count > 1 && requestedLanguage == nil && committed.isEmpty
                let stream = together ? try await recognizer.start(languages: simultaneousLanguages)
                                      : try await recognizer.start(language: current)
                guard !Task.isCancelled else { return }
                if state != .listening {
                    state = .listening
                    listeningSince = .now
                    // Before the first words only the start window applies.
                    armSilenceTimer(startTimeout)
                }
                let sessionStart = committed
                for try await transcript in stream {
                    guard !Task.isCancelled else { return }
                    text = Self.join(committed, transcript.text)
                    finalizedText = Self.join(committed, transcript.finalized)
                    if !transcript.text.trimmingCharacters(in: .whitespaces).isEmpty {
                        // On silence: a short pause ends it. Manual: no timer once words arrive.
                        if ending == .onSilence { armSilenceTimer(silenceTimeout) } else { silenceTask?.cancel() }
                    }
                    if let heard = transcript.language, heard != current {
                        // Listening in several languages: follow the one that fits the speech.
                        current = heard
                        self.language = heard
                    } else if !together {
                        checkLanguage(listening: current, transcript: transcript.text)
                    }
                }
                // Listening in the wrong language: drop what it misheard and continue in the right one.
                if let next = requestedLanguage, !stopRequested, !Task.isCancelled {
                    requestedLanguage = nil
                    switchedFrom = switchedFrom ?? current
                    current = next
                    self.language = next
                    text = sessionStart
                    finalizedText = sessionStart
                    continue
                }
                // Manual sessions outlast a recognizer that ends by itself: continue, appending.
                guard ending == .manual, onEnd == nil, !stopRequested, !Task.isCancelled,
                      restarts < Self.maxRestarts else { break }
                restarts += 1
                committed = text
            }
            finish()
        } catch SpeechRecognitionError.unsupported {
            fail(.unsupported)
        } catch SpeechRecognitionError.audioUnavailable {
            fail(.audio)
        } catch {
            if onEnd != nil {
                // Continuous mode: keep what was heard and let the owner start the next sentence.
                lastEndedWithError = true
                finish()
            } else if text.isEmpty {
                let ns = error as NSError
                fail(.recognizer("\(ns.domain) \(ns.code)"))
            } else {
                finish()
            }
        }
    }

    /// Once a few words are in, checks once whether the speech is in another candidate language.
    private func checkLanguage(listening: Language, transcript: String) {
        guard !languageChecked, !autoLanguageCandidates.isEmpty, requestedLanguage == nil,
              transcript.count >= 12 else { return }
        languageChecked = true
        guard let better = SpeechLanguageGuess.better(than: listening, transcript: transcript,
                                                      candidates: autoLanguageCandidates) else { return }
        requestedLanguage = better
        recognizer.stop()   // ends this stream; the loop restarts in `better`
    }

    /// "Undo" for an automatic switch, or picking a language by hand: listen in `language` from now on.
    func pin(_ language: Language) {
        guard isActive, language != self.language else { return }
        autoLanguageCandidates = []
        simultaneousLanguages = []
        switchedFrom = nil
        requestedLanguage = language
        recognizer.stop()
    }

    static func join(_ committed: String, _ next: String) -> String {
        let next = next.trimmingCharacters(in: .whitespaces)
        if committed.isEmpty { return next }
        return next.isEmpty ? committed : committed + " " + next
    }

    private func armSilenceTimer(_ timeout: Duration) {
        silenceTask?.cancel()
        silenceTask = Task {
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            // A pause after words (conversation turns) ends at once with what was heard, so the
            // translation is spoken without waiting for the recognizer to tidy up (user report
            // 2026-12-15: a delay before the spoken translation). The Stop button still waits.
            if ending == .onSilence, !text.trimmingCharacters(in: .whitespaces).isEmpty {
                stopRequested = true
                recognizer.stop()
                finish()
            } else {
                stop()
            }
        }
    }

    private func finish() {
        silenceTask?.cancel()
        listenTask?.cancel()
        recognizer.stop()
        state = .idle
        listeningSince = nil
        let callback = onFinish
        let ended = onEnd
        onFinish = nil
        onEnd = nil
        let final = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !final.isEmpty {
            record(nil)
            callback?(final)
        } else if ended == nil, callback != nil {
            // One-shot listening (not continuous recording) that heard nothing.
            record(.noSpeech)
        }
        ended?()
    }

    private func fail(_ reason: Failure) {
        silenceTask?.cancel()
        recognizer.stop()
        onFinish = nil
        onEnd = nil
        record(reason)
        state = .idle
        listeningSince = nil
    }
}
