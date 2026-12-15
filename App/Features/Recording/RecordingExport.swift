import UIKit
import FTCore

/// Turns a finished recording into shareable files: Markdown text and a paginated PDF (F27).
@MainActor
enum RecordingExport {
    static func timestamp(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
            : String(format: "%02d:%02d", total / 60, total % 60)
    }

    /// `language`: which translation goes under each sentence (nil: the main one).
    static func markdown(for item: RecordingItem, language: String? = nil) -> String {
        let language = language ?? item.translationLanguages.first
        let source = Language(item.sourceLanguage).displayName
        let target = Language(item.targetLanguage).displayName
        var lines = ["# \(item.title)", "",
                     "\(item.createdAt.formatted(date: .long, time: .shortened)) · \(timestamp(item.duration)) · \(source) → \(target)", ""]
        if let summary = item.summary {
            lines += ["## \(String(localized: "recording.summary"))", summary.summary, ""]
            if !summary.keyPoints.isEmpty {
                lines += ["## \(String(localized: "recording.keyPoints"))"] + summary.keyPoints.map { "- \($0)" } + [""]
            }
            if !summary.actionItems.isEmpty {
                lines += ["## \(String(localized: "recording.actionItems"))"] + summary.actionItems.map { "- [ ] \($0)" } + [""]
            }
            lines += ["_\(String(localized: "recording.summary.source"))_", ""]
        }
        let bookmarks = item.segments.filter(\.bookmarked)
        if !bookmarks.isEmpty {
            lines += ["## \(String(localized: "recording.bookmarks"))"]
            lines += bookmarks.map { "- [\(timestamp($0.start))] \($0.original)" }
            lines.append("")
        }
        lines += ["## \(String(localized: "recording.transcript"))"]
        for segment in item.segments {
            lines.append("**[\(timestamp(segment.start))]** \(segment.original)")
            if let language, let translation = segment.translation(in: language, primary: item.targetLanguage) {
                lines.append("> \(translation)")
            }
            lines.append("")
        }
        if item.segments.contains(where: { $0.engine == Engine.mlKit.description }) {
            lines.append("_Translations powered by Google Translate (ML Kit)_")
        }
        return lines.joined(separator: "\n")
    }

    /// Writes Markdown and PDF into a temporary folder for the share sheet.
    static func files(for item: RecordingItem, audio: URL?, language: String? = nil) throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(item.id.uuidString)")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // "Meeting_ko-ja": the language version is in the name when there is one.
        let base = safeFileName(item.title) + (language.map { "_\(item.sourceLanguage)-\($0)" } ?? "")
        let text = markdown(for: item, language: language)
        let markdownURL = folder.appending(path: "\(base).md")
        try text.write(to: markdownURL, atomically: true, encoding: .utf8)
        let pdfURL = folder.appending(path: "\(base).pdf")
        try pdf(from: text).write(to: pdfURL)
        var urls = [pdfURL, markdownURL]
        if let audio {
            let copy = folder.appending(path: "\(base).m4a")
            try FileManager.default.copyItem(at: audio, to: copy)
            urls.append(copy)
        }
        return urls
    }

    /// Simple, readable A4 pages from the Markdown text.
    static func pdf(from text: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let inset = page.insetBy(dx: 48, dy: 56)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        let body = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 11),
            .paragraphStyle: paragraph,
        ])
        let storage = NSTextStorage(attributedString: body)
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
        return cleaned.isEmpty ? "Recording" : String(cleaned.prefix(60))
    }
}
