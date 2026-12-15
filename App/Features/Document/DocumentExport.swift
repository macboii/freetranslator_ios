import UIKit

/// Builds shareable files from a translated document (F16). Runs off the main thread; nothing is kept after sharing.
enum DocumentExport {
    enum Format: String, CaseIterable, Sendable {
        /// Each original paragraph followed by its translation.
        case bilingualPDF
        /// The translation only.
        case translationPDF
        case text
    }

    struct Content: Sendable, Equatable {
        struct Paragraph: Sendable, Equatable {
            let page: Int
            let original: String
            let translation: String?
        }
        let title: String
        let source: String
        let target: String
        let paragraphs: [Paragraph]
        /// ML Kit results must say they come from Google Translate (docs/spikes/S2).
        let usedGoogle: Bool
    }

    /// Localized labels resolved on the main actor before the work moves off it.
    struct Labels: Sendable {
        let page: @Sendable (Int) -> String
    }

    static func fileName(for content: Content, format: Format) -> String {
        let base = safeFileName(content.title)
        switch format {
        case .bilingualPDF: return "\(base)_\(content.source)-\(content.target).pdf"
        case .translationPDF: return "\(base)_\(content.target).pdf"
        case .text: return "\(base)_\(content.target).txt"
        }
    }

    /// Writes the file into a temporary folder for the share sheet.
    @concurrent
    static func write(_ content: Content, format: Format, labels: Labels) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "document-export")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: fileName(for: content, format: format))
        switch format {
        case .text:
            try text(content).write(to: url, atomically: true, encoding: .utf8)
        case .bilingualPDF, .translationPDF:
            try pdf(content, bilingual: format == .bilingualPDF, labels: labels).write(to: url)
        }
        return url
    }

    /// Translations only, one paragraph per block.
    static func text(_ content: Content) -> String {
        var blocks = content.paragraphs.compactMap(\.translation)
        if content.usedGoogle { blocks.append("Translations powered by Google Translate") }
        return blocks.joined(separator: "\n\n")
    }

    static func pdf(_ content: Content, bilingual: Bool, labels: Labels) -> Data {
        let body = NSMutableAttributedString()
        let titleStyle = NSMutableParagraphStyle()
        titleStyle.paragraphSpacing = 12
        body.append(NSAttributedString(string: content.title + "\n", attributes: [
            .font: UIFont.systemFont(ofSize: 16, weight: .semibold), .paragraphStyle: titleStyle,
        ]))

        let pageStyle = NSMutableParagraphStyle()
        pageStyle.paragraphSpacingBefore = 14
        pageStyle.paragraphSpacing = 8
        let originalStyle = NSMutableParagraphStyle()
        originalStyle.lineSpacing = 2
        originalStyle.paragraphSpacing = 3
        let translationStyle = NSMutableParagraphStyle()
        translationStyle.lineSpacing = 3
        translationStyle.paragraphSpacing = bilingual ? 12 : 8

        var lastPage: Int?
        for paragraph in content.paragraphs {
            if paragraph.page != lastPage {
                lastPage = paragraph.page
                body.append(NSAttributedString(string: "— \(labels.page(paragraph.page)) —\n", attributes: [
                    .font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.gray, .paragraphStyle: pageStyle,
                ]))
            }
            if bilingual {
                body.append(NSAttributedString(string: paragraph.original + "\n", attributes: [
                    .font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.darkGray,
                    .paragraphStyle: originalStyle,
                ]))
            }
            if let translation = paragraph.translation {
                body.append(NSAttributedString(string: translation + "\n", attributes: [
                    .font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black,
                    .paragraphStyle: translationStyle,
                ]))
            }
        }
        if content.usedGoogle {
            body.append(NSAttributedString(string: "\nTranslations powered by Google Translate\n", attributes: [
                .font: UIFont.italicSystemFont(ofSize: 9), .foregroundColor: UIColor.gray,
            ]))
        }
        return render(body)
    }

    /// Lays the text out over as many A4 pages as needed.
    private static func render(_ text: NSAttributedString) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let inset = page.insetBy(dx: 48, dy: 56)
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            var glyphIndex = 0
            repeat {
                let container = NSTextContainer(size: inset.size)
                layout.addTextContainer(container)
                let range = layout.glyphRange(for: container)
                guard range.length > 0 else { break }
                context.beginPage()
                layout.drawGlyphs(forGlyphRange: range, at: inset.origin)
                glyphIndex = NSMaxRange(range)
            } while glyphIndex < layout.numberOfGlyphs
        }
    }

    private static func safeFileName(_ title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        return cleaned.isEmpty ? "Document" : String(cleaned.prefix(60))
    }
}
