import Foundation
import os
import FTCore

/// Several transcribers hear the same speech; this keeps each one's transcript and says which
/// language fits best. Device case (2026-12-15): "Hi, how are you" came out of a Korean-only
/// recognizer as "하이 하와유"; with English listening too, English must win, and "안녕하세요" Korean.
///
/// Long sessions (recordings) mix languages, so the choice is made per phrase: the transcribers'
/// finalized phrases are lined up by audio time and each stretch goes to the language that fits it
/// (device report 2026-12-15: Korean and English in one recording came out garbled).
final class LanguageChooser: Sendable {
    struct Phrase: Equatable, Sendable {
        var start: Double
        var end: Double
        var text: String
        var confidence: Double?
    }

    private struct Track {
        var phrases: [Phrase] = []
        /// Index of the first phrase not yet committed.
        var next = 0
        /// Audio time this transcriber has finalized through (nothing yet: not even the start).
        var covered = -Double.infinity
        var volatile = ""
    }

    private struct State {
        var tracks: [Track]
        var committed = ""
        var language: Language?
    }

    /// A transcriber this far behind the others is not waited for (it heard nothing there).
    static let lagAllowance = 3.0
    private static let slack = 0.1

    private let languages: [Language]
    private let state: OSAllocatedUnfairLock<State>

    init(languages: [Language]) {
        self.languages = languages
        state = OSAllocatedUnfairLock(initialState: State(tracks: Array(repeating: Track(), count: languages.count)))
    }

    /// Records a result from transcriber `index` covering `start...end` seconds of audio; returns the
    /// transcript so far: settled phrases in the language that fit each, then the best guess for the rest.
    func update(_ index: Int, text: String, isFinal: Bool, confidence: Double?,
                start: Double = 0, end: Double = 0) -> Transcript? {
        let languages = languages
        return state.withLock { state in
            guard state.tracks.indices.contains(index) else { return nil }
            if isFinal {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    state.tracks[index].phrases.append(Phrase(start: start, end: end, text: trimmed, confidence: confidence))
                }
                state.tracks[index].covered = max(state.tracks[index].covered, end)
                state.tracks[index].volatile = ""
            } else {
                state.tracks[index].volatile = text
            }
            Self.commit(&state, languages: languages, force: false)
            return Self.transcript(state, languages: languages)
        }
    }

    /// Settles everything once listening has ended.
    func flush() -> Transcript {
        let languages = languages
        return state.withLock { state in
            Self.commit(&state, languages: languages, force: true)
            return Self.transcript(state, languages: languages)
        }
    }

    /// Commits stretches of speech every transcriber has finalized (or given up on).
    private static func commit(_ state: inout State, languages: [Language], force: Bool) {
        while let group = nextGroup(state.tracks) {
            let leader = state.tracks.map(\.covered).max() ?? 0
            let settled = force || state.tracks.allSatisfy {
                $0.covered >= group.end - slack || leader >= group.end + lagAllowance
            }
            guard settled else { return }
            let scores = group.members.indices.map { i -> Double in
                let phrases = group.members[i]
                let confidences = phrases.compactMap(\.confidence)
                let confidence = confidences.isEmpty ? nil : confidences.reduce(0, +) / Double(confidences.count)
                return score(text: phrases.map(\.text).joined(separator: " "), confidence: confidence, language: languages[i])
            }
            guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }) else { return }
            let text = group.members[best].map(\.text).joined(separator: " ")
            if !text.isEmpty {
                state.committed += state.committed.isEmpty ? text : " " + text
                state.language = languages[best]
            }
            for i in state.tracks.indices { state.tracks[i].next += group.members[i].count }
        }
    }

    /// The earliest uncommitted phrase and every phrase of any track overlapping it (transitively).
    private static func nextGroup(_ tracks: [Track]) -> (end: Double, members: [[Phrase]])? {
        let heads = tracks.compactMap { $0.phrases.indices.contains($0.next) ? $0.phrases[$0.next] : nil }
        guard let seed = heads.min(by: { $0.start < $1.start }) else { return nil }
        var end = seed.end
        var taken = Array(repeating: 0, count: tracks.count)
        var grew = true
        while grew {
            grew = false
            for i in tracks.indices {
                let index = tracks[i].next + taken[i]
                guard tracks[i].phrases.indices.contains(index) else { continue }
                let phrase = tracks[i].phrases[index]
                if phrase.start < end - slack || phrase.start <= seed.start {
                    taken[i] += 1
                    end = max(end, phrase.end)
                    grew = true
                }
            }
        }
        let members = tracks.indices.map { i in Array(tracks[i].phrases[tracks[i].next..<(tracks[i].next + taken[i])]) }
        return (end, members)
    }

    /// Settled text, then the best-fitting transcriber's unsettled words.
    private static func transcript(_ state: State, languages: [Language]) -> Transcript {
        let rests = state.tracks.map { track in
            (track.phrases[track.next...].map(\.text) + [track.volatile]).filter { !$0.isEmpty }.joined(separator: " ")
        }
        let scores = rests.indices.map { score(text: rests[$0], confidence: nil, language: languages[$0]) }
        let best = rests.indices.max(by: { scores[$0] < scores[$1] })
        let rest = best.map { rests[$0] } ?? ""
        let language = rest.isEmpty ? state.language : best.map { languages[$0] }
        return Transcript(finalized: state.committed, volatile: rest, language: language ?? state.language)
    }

    /// Higher is better: the recognizer's own confidence, whether it wrote in its language's script,
    /// and whether the words read as that language. Empty transcripts lose.
    static func score(text: String, confidence: Double?, language: Language) -> Double {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return -10 }
        var score = confidence ?? 0.5
        if let written = SpeechLanguageGuess.dominantScript(trimmed) ?? SpeechLanguageGuess.script(ofText: trimmed) {
            score += written == SpeechLanguageGuess.script(of: language) ? 0.3 : -0.6
        }
        let recognizer = LanguageDetector(candidates: LanguageCatalog.planned.languages, minimumConfidence: 0.3)
        if let detected = recognizer.detect(trimmed) {
            score += detected == language ? 0.2 : -0.1
        }
        return score
    }
}
