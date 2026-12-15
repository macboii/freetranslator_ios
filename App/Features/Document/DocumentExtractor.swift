import Foundation
import PDFKit
import UIKit
import Vision

/// Reads text out of a PDF or plain-text file for document translation (F16).
/// Everything happens on device; the file is read once and never copied into the app.
enum DocumentExtractor {
    struct Page: Sendable, Equatable {
        let number: Int
        let paragraphs: [String]
    }

    enum Failure: Error { case unreadable }

    /// Default pages per part; the model takes the device's `DeviceBudget.documentPagesPerPart` instead.
    static let partSize = 20
    /// Engines translate long paragraphs slowly and some cap the input, so long paragraphs are split.
    static let maxParagraphLength = 1_200

    /// Opens the file and keeps it for reading part by part. Plain text files become a single page.
    actor Reader {
        nonisolated let pageCount: Int
        private let url: URL
        private let scoped: Bool
        private let pdf: PDFDocument?
        private let textPages: [Page]

        init(url: URL) throws {
            self.url = url
            scoped = url.startAccessingSecurityScopedResource()
            if url.pathExtension.lowercased() == "pdf" {
                guard let document = PDFDocument(url: url) else {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                    throw Failure.unreadable
                }
                pdf = document
                pageCount = document.pageCount
                textPages = []
            } else {
                pdf = nil
                let text: String
                do { text = try DocumentExtractor.plainText(at: url) } catch {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                    throw error
                }
                textPages = [Page(number: 1, paragraphs: DocumentExtractor.paragraphs(from: text))]
                pageCount = 1
            }
        }

        deinit {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }

        /// Reads pages `range` (0-based). Scanned pages without a text layer go through Vision text recognition.
        func pages(_ range: Range<Int>) async -> [Page] {
            guard let pdf else { return range.lowerBound == 0 ? textPages : [] }
            var pages: [Page] = []
            for index in range.clamped(to: 0..<pageCount) {
                guard let page = pdf.page(at: index) else { continue }
                let embedded = page.string ?? ""
                let text: String
                if embedded.trimmingCharacters(in: .whitespacesAndNewlines).count >= 20 {
                    text = embedded
                } else if let image = DocumentExtractor.render(page) {
                    text = await DocumentExtractor.recognize(image)
                } else {
                    text = ""
                }
                pages.append(Page(number: index + 1, paragraphs: DocumentExtractor.paragraphs(from: text)))
            }
            return pages
        }
    }

    static func plainText(at url: URL) throws -> String {
        switch url.pathExtension.lowercased() {
        case "rtf":
            let attributed = try NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                    documentAttributes: nil)
            return attributed.string
        default:
            if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
            var encoding = String.Encoding.utf8
            return try String(contentsOf: url, usedEncoding: &encoding)
        }
    }

    // MARK: - Paragraphs

    /// Rebuilds paragraphs from text whose lines were hard-wrapped (PDF text layers and OCR).
    /// A paragraph ends at a blank line, or at a line that ends a sentence and is clearly shorter than full lines.
    static func paragraphs(from text: String) -> [String] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let fullLength = lines.map(\.count).max() ?? 0

        var paragraphs: [String] = []
        var current = ""
        func flush() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { paragraphs.append(contentsOf: split(trimmed)) }
            current = ""
        }
        for line in lines {
            if line.isEmpty {
                flush()
                continue
            }
            current = join(current, line)
            if endsSentence(line), Double(line.count) < Double(fullLength) * 0.8 {
                flush()
            }
        }
        flush()
        return paragraphs
    }

    private static func join(_ text: String, _ line: String) -> String {
        guard let last = text.last else { return line }
        // "transla-\ntion" → "translation"; keep real hyphens like "on-device".
        if last == "-", text.dropLast().last?.isLetter == true, line.first?.isLowercase == true {
            return String(text.dropLast()) + line
        }
        if isCJK(last) || line.first.map(isCJK) == true { return text + line }
        return text + " " + line
    }

    private static func endsSentence(_ line: String) -> Bool {
        guard let last = line.last else { return false }
        return ".!?:;。！？：…\"”’)".contains(last)
    }

    private static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF: true
            default: false
            }
        }
    }

    /// Splits an over-long paragraph at sentence ends so each piece stays under `maxParagraphLength`.
    private static func split(_ paragraph: String) -> [String] {
        guard paragraph.count > maxParagraphLength else { return [paragraph] }
        var pieces: [String] = []
        var current = ""
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence else { return }
            if !current.isEmpty, current.count + sentence.count > maxParagraphLength {
                pieces.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
            current += sentence
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty {
            pieces.append(current.trimmingCharacters(in: .whitespaces))
        }
        // A single sentence longer than the limit stays whole rather than being cut mid-sentence.
        return pieces.isEmpty ? [paragraph] : pieces
    }

    // MARK: - Scanned pages

    /// Draws a page at up to 2,000 px on its long side, enough for accurate recognition without much memory.
    static func render(_ page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let scale = min(2.0, 2_000 / max(bounds.width, bounds.height, 1))
        return page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox).cgImage
    }

    /// Recognizes the text of a rendered page without a text layer, adding blank lines at large vertical gaps
    /// so `paragraphs(from:)` can find paragraph ends.
    static func recognize(_ cgImage: CGImage) async -> String {

        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        guard let observations = try? await request.perform(on: cgImage) else { return "" }

        struct Line { let text: String; let top: CGFloat; let bottom: CGFloat; let left: CGFloat }
        let lines: [Line] = observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string,
                  !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let box = observation.boundingBox.cgRect
            // Vision is bottom-left based; convert to top-down reading order.
            return Line(text: text, top: 1 - box.maxY, bottom: 1 - box.minY, left: box.minX)
        }
        .sorted { abs($0.top - $1.top) < 0.005 ? $0.left < $1.left : $0.top < $1.top }

        var output: [String] = []
        for (index, line) in lines.enumerated() {
            if index > 0 {
                let previous = lines[index - 1]
                let gap = line.top - previous.bottom
                if gap > (previous.bottom - previous.top) * 0.9 { output.append("") }
            }
            output.append(line.text)
        }
        return output.joined(separator: "\n")
    }
}
