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
    }

    /// Words with their start times → sentences, ending at . ? ! (and their CJK forms), and never
    /// longer than `maxSeconds` of speech.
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

    /// iOS 26+: SpeechAnalyzer over the file. Earlier systems keep the live transcript.
    static func transcribe(url: URL, language: Language,
                           progress: @escaping @Sendable (Double) -> Void) async throws -> [Sentence] {
        guard #available(iOS 26, *) else { throw Failure.unavailable }
        let words = try await AnalyzerFile.words(url: url, identifier: SpeechLocale.identifier(for: language),
                                                 progress: progress)
        return sentences(from: words)
    }
}

@available(iOS 26, *)
private enum AnalyzerFile {
    @concurrent
    static func words(url: URL, identifier: String,
                      progress: @escaping @Sendable (Double) -> Void) async throws -> [(text: String, start: TimeInterval)] {
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            throw FileTranscriber.Failure.unsupported
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.audioTimeRange])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        let file = try AVAudioFile(forReading: url)
        let duration = max(1, Double(file.length) / file.processingFormat.sampleRate)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task {
            var words: [(text: String, start: TimeInterval)] = []
            for try await result in transcriber.results {
                for run in result.text.runs {
                    let piece = String(result.text[run.range].characters)
                    let start = run.audioTimeRange?.start.seconds ?? result.range.start.seconds
                    words.append((piece, start.isFinite ? start : 0))
                }
                // A space between results, which arrive as separate phrases.
                words.append((" ", result.range.end.seconds))
                progress(min(0.99, result.range.end.seconds / duration))
            }
            return words
        }
        if let last = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let words = try await collector.value
        progress(1)
        return words
    }
}
