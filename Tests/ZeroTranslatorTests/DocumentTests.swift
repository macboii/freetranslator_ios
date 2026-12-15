import Testing
import Foundation
import UIKit
import PDFKit
import FTCore
@testable import ZeroTranslator

@Suite struct DocumentParagraphTests {
    @Test func wrappedLinesJoinIntoOneParagraph() {
        let text = """
        Over 50 years since enactment of a ban on supersonic flights in U.S.
        airspace, Congress sent legislation to President Donald Trump on Monday
        that would pave the way for faster passenger flights.

        The bill now goes to the President.
        """
        let paragraphs = DocumentExtractor.paragraphs(from: text)
        #expect(paragraphs.count == 2)
        #expect(paragraphs[0].hasPrefix("Over 50 years"))
        #expect(paragraphs[0].contains("U.S. airspace"))
        #expect(paragraphs[1] == "The bill now goes to the President.")
    }

    @Test func shortSentenceEndingLineEndsParagraph() {
        let text = """
        This is a long line that fills the whole width of the column in the PDF.
        It ends here.
        A new paragraph starts on the next line and also fills the column width.
        """
        #expect(DocumentExtractor.paragraphs(from: text).count == 2)
    }

    @Test func hyphenatedWordsAreRejoined() {
        let paragraphs = DocumentExtractor.paragraphs(from: "on-device trans-\nlation works")
        #expect(paragraphs == ["on-device translation works"])
    }

    @Test func cjkLinesJoinWithoutSpaces() {
        let paragraphs = DocumentExtractor.paragraphs(from: "これは長い文章の\n途中で改行された行です")
        #expect(paragraphs == ["これは長い文章の途中で改行された行です"])
    }

    @Test func longParagraphsAreSplitAtSentences() {
        let sentence = "This sentence is repeated to build one very long paragraph for the engine. "
        let paragraphs = DocumentExtractor.paragraphs(from: String(repeating: sentence, count: 40))
        #expect(paragraphs.count > 1)
        #expect(paragraphs.allSatisfy { $0.count <= DocumentExtractor.maxParagraphLength })
    }
}

/// Writes a text PDF with `pages` pages, each with two paragraphs mentioning its page number.
private func makePDF(pages: Int) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "doc-\(UUID().uuidString).pdf")
    let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
    let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
        for page in 1...pages {
            context.beginPage()
            let text = "Page \(page) explains how the station works for every traveler.\n\n"
                + "The second paragraph on page \(page) says where the exit is."
            (text as NSString).draw(in: bounds.insetBy(dx: 48, dy: 56),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
        }
    }
    try data.write(to: url)
    return url
}

@Suite struct DocumentReaderTests {
    @Test func readsPDFPartByPart() async throws {
        let url = try makePDF(pages: 45)
        let reader = try DocumentExtractor.Reader(url: url)
        #expect(reader.pageCount == 45)
        let first = await reader.pages(0..<DocumentExtractor.partSize)
        #expect(first.count == 20)
        #expect(first[0].number == 1)
        #expect(first[0].paragraphs.first?.contains("Page 1") == true)
        let last = await reader.pages(40..<60)
        #expect(last.map(\.number) == Array(41...45))
    }

    @Test func plainTextIsOnePage() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "doc-\(UUID().uuidString).txt")
        try "First paragraph.\n\nSecond paragraph.".write(to: url, atomically: true, encoding: .utf8)
        let reader = try DocumentExtractor.Reader(url: url)
        #expect(reader.pageCount == 1)
        let pages = await reader.pages(0..<20)
        #expect(pages.first?.paragraphs == ["First paragraph.", "Second paragraph."])
    }

    @Test func unreadableFileFails() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "doc-\(UUID().uuidString).pdf")
        try Data("not a pdf".utf8).write(to: url)
        #expect(throws: (any Error).self) { try DocumentExtractor.Reader(url: url) }
    }
}

@MainActor
@Suite struct DocumentTranslateModelTests {
    private func wait(for model: DocumentTranslateModel, timeout: Duration = .seconds(20)) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            switch model.phase {
            case .opening, .translating, .downloading: try? await Task.sleep(for: .milliseconds(20))
            default: return
            }
        }
    }

    @Test func translatesEveryPartInOrder() async throws {
        let url = try makePDF(pages: 25)
        let engine = FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))
        let model = DocumentTranslateModel(url: url, target: .korean, registry: EngineRegistry(engines: [engine]))
        model.start()
        await wait(for: model)
        #expect(model.phase == .done)
        #expect(model.pageCount == 25)
        #expect(model.pagesRead == 25)
        #expect(model.detected == .english)
        #expect(model.engine == .appleStandard)
        // Each page's text is present once, in page order (paragraph splits depend on the PDF's line breaks).
        #expect(Set(model.paragraphs.map(\.page)) == Set(1...25))
        #expect(model.paragraphs.contains { $0.original.contains("Page 25") && $0.original.contains("traveler") })
        #expect(model.paragraphs.allSatisfy { $0.translation?.contains("ko:") == true })
        #expect(model.paragraphs.map(\.page) == model.paragraphs.map(\.page).sorted())
        #expect(model.isFinished)
    }

    @Test func hotDeviceUsesSmallerPartsAndStillFinishes() async throws {
        let url = try makePDF(pages: 12)
        let engine = FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))
        let model = DocumentTranslateModel(url: url, target: .korean, registry: EngineRegistry(engines: [engine]))
        let hot = DeviceBudget(memoryBytes: 4 * 1_073_741_824, heat: .critical)
        #expect(hot.documentPagesPerPart == 5)
        model.budget = { hot }
        model.start()
        await wait(for: model)
        #expect(model.phase == .done)
        #expect(model.pagesRead == 12)
    }

    @Test func missingLanguageAsksForDownloadThenContinues() async throws {
        let url = try makePDF(pages: 3)
        let engine = FakeTranslationEngine(.mlKit, delay: .milliseconds(1), status: { _ in .needsDownload })
        let model = DocumentTranslateModel(url: url, target: .korean, registry: EngineRegistry(engines: [engine]))
        model.start()
        await wait(for: model)
        #expect(model.phase == .needsDownload(.mlKit))
        model.downloadAndContinue()
        await wait(for: model)
        #expect(model.phase == .done)
        #expect(model.engine == .mlKit)
        #expect(model.exportContent.usedGoogle)
    }

    @Test func changingTargetRetranslates() async throws {
        let url = try makePDF(pages: 2)
        let engine = FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))
        let model = DocumentTranslateModel(url: url, target: .korean, registry: EngineRegistry(engines: [engine]))
        model.start()
        await wait(for: model)
        model.setTarget(Language("ja"))
        try await Task.sleep(for: .milliseconds(5))
        await wait(for: model)
        #expect(model.phase == .done)
        #expect(model.paragraphs.allSatisfy { $0.translation?.contains("ja:") == true })
    }
}

@Suite struct DocumentExportTests {
    private let content = DocumentExport.Content(
        title: "Contract", source: "en", target: "ko",
        paragraphs: [.init(page: 1, original: "Hello.", translation: "안녕하세요."),
                     .init(page: 2, original: "Bye.", translation: nil)],
        usedGoogle: true)

    @Test func fileNamesShowLanguages() {
        #expect(DocumentExport.fileName(for: content, format: .bilingualPDF) == "Contract_en-ko.pdf")
        #expect(DocumentExport.fileName(for: content, format: .translationPDF) == "Contract_ko.pdf")
    }

    @Test func textHasTranslationsAndAttribution() {
        let text = DocumentExport.text(content)
        #expect(text.contains("안녕하세요."))
        #expect(!text.contains("Hello."))
        #expect(text.contains("Google Translate"))
    }

    @Test func pdfsAreValidAndBilingualHoldsBoth() throws {
        let labels = DocumentExport.Labels(page: { "Page \($0)" })
        let bilingual = try #require(PDFDocument(data: DocumentExport.pdf(content, bilingual: true, labels: labels)))
        let translated = try #require(PDFDocument(data: DocumentExport.pdf(content, bilingual: false, labels: labels)))
        let bilingualText = bilingual.string ?? ""
        let translatedText = translated.string ?? ""
        #expect(bilingualText.contains("Hello.") && bilingualText.contains("안녕하세요."))
        #expect(translatedText.contains("안녕하세요.") && !translatedText.contains("Hello."))
    }
}

@Suite struct DocumentWordLinkTests {
    private func words(in attributed: AttributedString) -> [String] {
        attributed.runs.compactMap { run in run.link.flatMap(DocumentWordLinks.word(from:)) }
    }

    @Test func everyWordBecomesADictionaryLink() {
        let linked = DocumentWordLinks.linked("The station is 2 km away.", language: .english)
        #expect(words(in: linked) == ["The", "station", "is", "km", "away"])
        #expect(String(linked.characters) == "The station is 2 km away.")
    }

    @Test func nonLatinWordsSurviveTheLink() {
        let linked = DocumentWordLinks.linked("역이 어디에 있나요?", language: .korean)
        #expect(words(in: linked).contains("어디에"))
    }
}
