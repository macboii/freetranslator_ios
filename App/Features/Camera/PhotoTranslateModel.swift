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

    struct RecognizedLine: Sendable {
        let text: String
        let rect: CGRect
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
            guard let text = observation.topCandidates(1).first?.string,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let box = observation.boundingBox.cgRect
            // Vision is bottom-left based; the overlay draws from the top-left.
            let rect = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
            return RecognizedLine(text: text, rect: rect)
        }
        return lines.sorted { abs($0.rect.minY - $1.rect.minY) < 0.01 ? $0.rect.minX < $1.rect.minX : $0.rect.minY < $1.rect.minY }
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
