import Foundation
import os
import FTCore

/// Several transcribers hear the same speech; this keeps each one's transcript and says which
/// language fits best. Device case (2026-12-15): "Hi, how are you" came out of a Korean-only
/// recognizer as "하이 하와유"; with English listening too, English must win, and "안녕하세요" Korean.
final class LanguageChooser: Sendable {
    private struct Track {
        var finalized = ""
        var volatile = ""
        var confidenceSum = 0.0
        var confidenceCount = 0
    }

    private let languages: [Language]
    private let tracks: OSAllocatedUnfairLock<[Track]>

    init(languages: [Language]) {
        self.languages = languages
        tracks = OSAllocatedUnfairLock(initialState: Array(repeating: Track(), count: languages.count))
    }

    /// Records a result from transcriber `index`; returns the best transcript so far.
    func update(_ index: Int, text: String, isFinal: Bool, confidence: Double?) -> Transcript? {
        let languages = languages
        return tracks.withLock { tracks in
            guard tracks.indices.contains(index) else { return nil }
            if isFinal {
                tracks[index].finalized += tracks[index].finalized.isEmpty ? text : " " + text
                tracks[index].volatile = ""
            } else {
                tracks[index].volatile = text
            }
            if let confidence {
                tracks[index].confidenceSum += confidence
                tracks[index].confidenceCount += 1
            }
            let scores = tracks.indices.map { i in
                let track = tracks[i]
                let text = [track.finalized, track.volatile].filter { !$0.isEmpty }.joined(separator: " ")
                let confidence = track.confidenceCount > 0 ? track.confidenceSum / Double(track.confidenceCount) : nil
                return Self.score(text: text, confidence: confidence, language: languages[i])
            }
            guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }) else { return nil }
            return Transcript(finalized: tracks[best].finalized, volatile: tracks[best].volatile, language: languages[best])
        }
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
