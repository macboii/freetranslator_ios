import Foundation
import FTCore

/// Document translation (F16): read the file part by part, translate paragraphs in order,
/// and show original and translation together. There is no page limit; only text is kept in memory.
@MainActor
@Observable
final class DocumentTranslateModel {
    struct Paragraph: Identifiable, Equatable {
        let id: Int
        let page: Int
        let original: String
        var translation: String?
        var failed = false
    }

    enum Phase: Equatable {
        case opening
        case translating
        case done
        case cancelled
        /// The pair can be translated after downloading `engine`'s data.
        case needsDownload(Engine)
        case downloading
        case unsupported
        case empty
        case failed
    }

    let fileName: String
    private(set) var phase: Phase = .opening
    private(set) var paragraphs: [Paragraph] = []
    private(set) var pageCount = 0
    /// Pages read so far (they are read one part at a time).
    private(set) var pagesRead = 0
    /// `nil` means auto detect.
    private(set) var source: Language?
    private(set) var detected: Language?
    private(set) var target: Language
    private(set) var engine: Engine?

    var effectiveSource: Language? { source ?? detected }
    var hasTranslation: Bool { paragraphs.contains { $0.translation != nil } }
    var pair: LanguagePair? { effectiveSource.map { LanguagePair(source: $0, target: target) } }
    /// Last page whose paragraphs are all translated (or failed), for "translated up to page N".
    var pagesTranslated: Int {
        guard let firstOpen = paragraphs.first(where: { $0.translation == nil && !$0.failed }) else { return pagesRead }
        return max(firstOpen.page - 1, 0)
    }
    var isFinished: Bool { pagesRead >= pageCount && !paragraphs.contains { $0.translation == nil && !$0.failed } }

    private let url: URL
    private let registry: EngineRegistry
    private let router: EngineRouter
    private let detector: LanguageDetector
    /// Device budget, read again before each part so heat lowers the part size right away.
    @ObservationIgnored var budget: () -> DeviceBudget = {
        DeviceBudget(memoryBytes: ProcessInfo.processInfo.physicalMemory, heat: .nominal)
    }
    @ObservationIgnored private var reader: DocumentExtractor.Reader?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    init(url: URL, target: Language, registry: EngineRegistry, router: EngineRouter = EngineRouter(),
         catalog: LanguageCatalog = .planned) {
        self.url = url
        self.fileName = url.deletingPathExtension().lastPathComponent
        self.target = target
        self.registry = registry
        self.router = router
        self.detector = LanguageDetector(candidates: catalog.languages)
    }

    func start() {
        guard reader == nil else { return }
        let url = url
        task = Task { [weak self] in
            let reader: DocumentExtractor.Reader
            do {
                reader = try await Task.detached { try DocumentExtractor.Reader(url: url) }.value
            } catch {
                self?.phase = .failed
                return
            }
            guard let self else { return }
            self.reader = reader
            pageCount = reader.pageCount
            await run()
        }
    }

    func setSource(_ language: Language?) {
        guard language != source else { return }
        source = language
        restart()
    }

    func setTarget(_ language: Language) {
        guard language != target else { return }
        target = language
        restart()
    }

    func cancel() {
        task?.cancel()
        generation += 1
        if phase == .translating { phase = .cancelled }
    }

    /// Continues where it stopped (after a cancel, a language change or a download).
    func resume() {
        task?.cancel()
        task = Task { [weak self] in await self?.run() }
    }

    func downloadAndContinue() {
        guard case .needsDownload(let engine) = phase, let pair, let target = registry.engine(engine) else { return }
        phase = .downloading
        task?.cancel()
        task = Task { [weak self] in
            do {
                try await target.prepare(pair)
            } catch {
                self?.phase = .needsDownload(engine)
                return
            }
            await self?.run()
        }
    }

    private func restart() {
        task?.cancel()
        for index in paragraphs.indices {
            paragraphs[index].translation = nil
            paragraphs[index].failed = false
        }
        engine = nil
        guard reader != nil else { return }
        resume()
    }

    /// Adds already-read pages; `run()` uses it for each part and tests use it to feed text without files.
    func append(_ pages: [DocumentExtractor.Page]) {
        var id = paragraphs.count
        for page in pages {
            for text in page.paragraphs {
                paragraphs.append(Paragraph(id: id, page: page.number, original: text))
                id += 1
            }
            pagesRead = max(pagesRead, page.number)
        }
        if detected == nil {
            let sample = paragraphs.prefix(20).map(\.original).joined(separator: "\n")
            detected = detector.detect(String(sample.prefix(2_000)))
        }
    }

    /// Translates what is read, then reads and translates the next part, until the end of the file.
    func run() async {
        generation += 1
        let current = generation
        phase = .translating
        while current == generation, !Task.isCancelled {
            if !(await translatePending(current)) { return }
            guard let reader, pagesRead < pageCount else { break }
            let next = pagesRead..<min(pagesRead + max(budget().documentPagesPerPart, 1), pageCount)
            let pages = await reader.pages(next)
            guard current == generation, !Task.isCancelled else { return }
            append(pages)
            // A part may be all images with no text; still count its pages as read.
            pagesRead = max(pagesRead, next.upperBound)
        }
        guard current == generation, !Task.isCancelled else { return }
        phase = paragraphs.isEmpty ? .empty : .done
    }

    /// Translates paragraphs that have no result yet. Returns `false` when it had to stop (needs download, etc.).
    private func translatePending(_ current: Int) async -> Bool {
        guard paragraphs.contains(where: { $0.translation == nil && !$0.failed }) else { return true }
        guard let pair else {
            phase = .unsupported
            return false
        }
        if pair.isIdentity {
            for index in paragraphs.indices where paragraphs[index].translation == nil {
                paragraphs[index].translation = paragraphs[index].original
            }
            return true
        }
        if engine == nil {
            // A document can wait, so it takes the quality-first single-engine route used for photos.
            let statuses = await registry.statuses(for: pair)
            let plan = router.route(pair, statuses: statuses, context: .photo)
            guard current == generation else { return false }
            guard let primary = plan.primary else {
                // Only the text context lists downloadable engines; ask it which download would unlock the pair.
                let downloadable = router.route(pair, statuses: statuses, context: .text).downloadable.first
                phase = downloadable.map { .needsDownload($0) } ?? .unsupported
                return false
            }
            engine = primary
        }
        guard let engine else { return false }
        for index in paragraphs.indices where paragraphs[index].translation == nil && !paragraphs[index].failed {
            if Task.isCancelled || current != generation { return false }
            do {
                let output = try await registry.translate(paragraphs[index].original, pair: pair, with: engine)
                guard current == generation else { return false }
                paragraphs[index].translation = output
            } catch {
                guard current == generation else { return false }
                paragraphs[index].failed = true
            }
        }
        return true
    }

    // MARK: - Export

    /// Translated paragraphs so far; exporting mid-way shares what is done.
    var exportContent: DocumentExport.Content {
        DocumentExport.Content(
            title: fileName,
            source: effectiveSource?.code ?? "",
            target: target.code,
            paragraphs: paragraphs.map { .init(page: $0.page, original: $0.original, translation: $0.translation) },
            usedGoogle: engine == .mlKit)
    }
}
