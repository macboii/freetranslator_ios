import SwiftUI
import Vision
import FTCore

/// Photo / screenshot translation (F5): numbered text blocks on the image, the same numbers in a list.
/// The image is processed in memory only and never saved.
@MainActor
@Observable
final class PhotoTranslateModel {
    struct Block: Identifiable, Equatable {
        let id: Int
        let original: String
        /// Normalized rect with a top-left origin (0…1).
        let rect: CGRect
        var translation: String?
        var engine: Engine?
        var failed = false
    }

    enum Phase: Equatable { case recognizing, translating, done, noText }

    let image: UIImage
    private(set) var blocks: [Block] = []
    private(set) var phase: Phase = .recognizing

    private let translator: ScanTranslator
    private let languages: () -> (source: Language?, target: Language)

    init(image: UIImage, translator: ScanTranslator,
         languages: @escaping () -> (source: Language?, target: Language)) {
        self.image = image
        self.translator = translator
        self.languages = languages
    }

    func run() async {
        guard let cgImage = image.cgImage else {
            phase = .noText
            return
        }
        let lines = await Self.recognize(cgImage, orientation: image.imageOrientation)
        blocks = lines.enumerated().map { index, line in
            Block(id: index + 1, original: line.text, rect: line.rect)
        }
        guard !blocks.isEmpty else {
            phase = .noText
            return
        }
        phase = .translating
        let (source, target) = languages()
        for index in blocks.indices {
            // Photos can wait, so they use the quality-first route (docs/02 §4.1.1).
            if let result = await translator.translate(blocks[index].original, source: source, target: target,
                                                       context: .photo) {
                blocks[index].translation = result.text
                blocks[index].engine = result.engine
            } else {
                blocks[index].failed = true
            }
        }
        phase = .done
    }

    struct RecognizedLine: Sendable, Equatable {
        var text: String
        var rect: CGRect
        var confidence: Float = 1
        /// Height of the last printed line (paragraphs grow; the text size does not).
        var lineHeight: CGFloat = 0
    }

    /// Vision returns one observation per printed line; translating lines alone breaks sentences
    /// (user report 2026-12-15: a CNN headline over five lines came back as five nonsense pieces).
    /// Lines are joined into paragraphs when they sit close below each other, have a similar text size
    /// and overlap horizontally; a line ending a sentence prefers to end the paragraph. Logo scraps
    /// ("CN") and low-confidence crumbs are dropped.
    nonisolated static func paragraphs(from lines: [RecognizedLine]) -> [RecognizedLine] {
        let kept = lines.filter { !isNoise($0) }
        var paragraphs: [RecognizedLine] = []
        for line in kept.sorted(by: { $0.rect.minY < $1.rect.minY }) {
            if let index = paragraphs.lastIndex(where: { continues($0, with: line) }) {
                paragraphs[index] = joined(paragraphs[index], line)
            } else {
                paragraphs.append(line)
            }
        }
        return paragraphs.sorted { abs($0.rect.minY - $1.rect.minY) < 0.01 ? $0.rect.minX < $1.rect.minX : $0.rect.minY < $1.rect.minY }
    }

    private nonisolated static func isNoise(_ line: RecognizedLine) -> Bool {
        let letters = line.text.filter { $0.isLetter || $0.isNumber }
        if letters.isEmpty { return true }
        return letters.count <= 2 && line.confidence < 0.6
    }

    /// Whether `line` reads as the next line of `paragraph`.
    private nonisolated static func continues(_ paragraph: RecognizedLine, with line: RecognizedLine) -> Bool {
        let lineHeight = line.rect.height
        let previousHeight = paragraph.lineHeight > 0 ? paragraph.lineHeight : paragraph.rect.height
        guard previousHeight > 0, lineHeight > 0 else { return false }
        let sizeRatio = lineHeight / previousHeight
        guard sizeRatio > 0.7, sizeRatio < 1.3 else { return false }
        let gap = line.rect.minY - paragraph.rect.maxY
        guard gap > -0.5 * lineHeight else { return false }
        let endsSentence = paragraph.text.trimmingCharacters(in: .whitespaces).last.map { ".!?。！？".contains($0) } ?? false
        guard gap <= (endsSentence ? 0.4 : 0.8) * lineHeight else { return false }
        let overlap = min(paragraph.rect.maxX, line.rect.maxX) - max(paragraph.rect.minX, line.rect.minX)
        let alignedLeft = abs(paragraph.rect.minX - line.rect.minX) < 2 * lineHeight
        return overlap > 0.3 * min(paragraph.rect.width, line.rect.width) || alignedLeft
    }

    private nonisolated static func joined(_ paragraph: RecognizedLine, _ line: RecognizedLine) -> RecognizedLine {
        var text = paragraph.text
        if text.hasSuffix("-") {
            text.removeLast()          // a word broken across lines
        } else if !(text.last.map(isCJK) ?? false) || !(line.text.first.map(isCJK) ?? false) {
            text += " "
        }
        text += line.text
        return RecognizedLine(text: text, rect: paragraph.rect.union(line.rect),
                              confidence: min(paragraph.confidence, line.confidence), lineHeight: line.rect.height)
    }

    private nonisolated static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }

    /// Vision text recognition off the main thread, merged into reading-order blocks.
    @concurrent
    private nonisolated static func recognize(_ image: CGImage, orientation: UIImage.Orientation) async -> [RecognizedLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        guard let observations = try? await request.perform(on: image, orientation: CGImagePropertyOrientation(orientation))
        else { return [] }
        let lines: [RecognizedLine] = observations.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first,
                  !candidate.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let text = candidate.string
            let box = observation.boundingBox.cgRect
            // Vision is bottom-left based; the overlay draws from the top-left.
            let rect = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
            return RecognizedLine(text: text, rect: rect, confidence: candidate.confidence)
        }
        return paragraphs(from: lines)
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
