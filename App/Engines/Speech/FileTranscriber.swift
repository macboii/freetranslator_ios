import AVFoundation
import Speech
import FTCore

/// Second pass for recordings: the saved audio file, transcribed as a whole after recording ends.
/// Without the live microphone's constraints the recognizer hears everything once, in order, with
/// a time for every word, so sentences come from its own boundaries (user decision 2026-12-15).
enum FileTranscriber {
    struct Sentence: Equatable, Sendable {
        var start: TimeInterval
        var text: String
        var language: Language? = nil
    }

    /// One phrase the recognizer settled: its words with times, and how sure it was.
    struct Phrase: Sendable {
        var start: TimeInterval
        var end: TimeInterval
        var confidence: Double?
        var words: [(text: String, start: TimeInterval)]
        var language: Language

        var text: String { words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// A meeting can switch language (device recording 2026-12-15: 15 s Korean, then English). Each
    /// language's transcriber writes nonsense for the other's speech, so for every stretch of time the
    /// phrase that best fits its own language wins (confidence, writing system, language detection).
    static func merge(_ phrases: [Phrase]) -> [Phrase] {
        let ranked = phrases
            .filter { !$0.text.isEmpty }
            .map { ($0, LanguageChooser.score(text: $0.text, confidence: $0.confidence, language: $0.language)) }
            .sorted { $0.1 > $1.1 }
        var chosen: [Phrase] = []
        for (phrase, _) in ranked {
            let length = max(0.1, phrase.end - phrase.start)
            let overlapping = chosen.contains { other in
                let shared = min(phrase.end, other.end) - max(phrase.start, other.start)
                return shared > 0.3 * length || shared > 0.3 * max(0.1, other.end - other.start)
            }
            if !overlapping { chosen.append(phrase) }
        }
        return chosen.sorted { $0.start < $1.start }
    }

    /// Phrases → sentences, ending at . ? ! (and their CJK forms), at a change of language, and never
    /// longer than `maxSeconds` of speech.
    static func sentences(from phrases: [Phrase], maxSeconds: TimeInterval = 28) -> [Sentence] {
        var result: [Sentence] = []
        for phrase in phrases {
            let words = phrase.words + [(" ", phrase.end)]
            for sentence in sentences(from: words, maxSeconds: maxSeconds) {
                result.append(Sentence(start: sentence.start, text: sentence.text, language: phrase.language))
            }
        }
        return result
    }

    /// Words with their start times → sentences.
    static func sentences(from words: [(text: String, start: TimeInterval)], maxSeconds: TimeInterval = 28) -> [Sentence] {
        var result: [Sentence] = []
        var current: Sentence?
        for word in words {
            let piece = word.text
            guard !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                current?.text += piece
                continue
            }
            if current == nil { current = Sentence(start: word.start, text: "") }
            if let open = current, word.start - open.start >= maxSeconds, !open.text.isEmpty {
                result.append(open)
                current = Sentence(start: word.start, text: "")
            }
            current?.text += piece
            if RecordingSessionModel.endsSentence(piece.trimmingCharacters(in: .whitespaces)), let done = current {
                result.append(done)
                current = nil
            }
        }
        if let current { result.append(current) }
        return result
            .map { Sentence(start: $0.start, text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.text.isEmpty }
    }

    enum Failure: Error { case unsupported, unavailable }

    /// iOS 26+: SpeechAnalyzer over the file, once per candidate language, merged by fit.
    static func transcribe(url: URL, languages: [Language],
                           progress: @escaping @Sendable (Double) -> Void) async throws -> [Sentence] {
        guard #available(iOS 26, *) else { throw Failure.unavailable }
        // Quiet recordings are made louder first; that alone turns a garbled transcript into a right one.
        let louder = try? AudioLevel.normalizedCopy(of: url)
        defer { if let louder { try? FileManager.default.removeItem(at: louder) } }
        let url = louder ?? url
        var phrases: [Phrase] = []
        var transcribed = 0
        for (index, language) in languages.enumerated() {
            let share = 1 / Double(languages.count)
            do {
                phrases += try await AnalyzerFile.phrases(url: url, language: language) { value in
                    progress(min(0.99, (Double(index) + value) * share))
                }
                transcribed += 1
            } catch FileTranscriber.Failure.unsupported where index > 0 {
                continue   // a second language this device cannot transcribe: the first one alone
            }
        }
        guard transcribed > 0 else { throw Failure.unsupported }
        progress(1)
        return sentences(from: languages.count > 1 ? merge(phrases) : phrases)
    }
}

@available(iOS 26, *)
private enum AnalyzerFile {
    @concurrent
    static func phrases(url: URL, language: Language,
                        progress: @escaping @Sendable (Double) -> Void) async throws -> [FileTranscriber.Phrase] {
        let identifier = SpeechLocale.identifier(for: language)
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            throw FileTranscriber.Failure.unsupported
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange, .transcriptionConfidence])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let file = try AVAudioFile(forReading: url)
        let duration = max(1, Double(file.length) / file.processingFormat.sampleRate)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task {
            var phrases: [FileTranscriber.Phrase] = []
            for try await result in transcriber.results {
                var words: [(text: String, start: TimeInterval)] = []
                var sum = 0.0, count = 0
                for run in result.text.runs {
                    let piece = String(result.text[run.range].characters)
                    let start = run.audioTimeRange?.start.seconds ?? result.range.start.seconds
                    words.append((piece, start.isFinite ? start : 0))
                    if let confidence = run.transcriptionConfidence {
                        sum += confidence
                        count += 1
                    }
                }
                phrases.append(FileTranscriber.Phrase(
                    start: result.range.start.seconds, end: result.range.end.seconds,
                    confidence: count > 0 ? sum / Double(count) : nil, words: words, language: language))
                progress(min(0.99, result.range.end.seconds / duration))
            }
            return phrases
        }
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collector.value
    }
}
