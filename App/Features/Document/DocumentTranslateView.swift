import SwiftUI
import FTCore

/// Original and translation shown together, paragraph by paragraph (F16).
/// Tapping a word in the original opens the same dictionary popup as the translate screen.
struct DocumentTranslateView: View {
    enum Mode: String, CaseIterable { case bilingual, translation, original }

    @State var model: DocumentTranslateModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(AppEnvironment.self) private var environment
    @Environment(SpeechSynthesizer.self) private var speech
    @State private var mode: Mode = .bilingual
    @State private var popup: WordLookupModel?
    @State private var shareItems: [Any]?
    @State private var toast: LocalizedStringKey?
    @AppStorage("document.lastPDFFormat") private var lastPDFFormat = DocumentExport.Format.bilingualPDF.rawValue

    private let catalog = LanguageCatalog.planned

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.s, pinnedViews: []) {
                    header
                    content
                }
                .padding(.horizontal, Spacing.m)
                .padding(.bottom, Spacing.xl)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(Text(verbatim: model.fileName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.close") {
                        model.cancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) { shareMenu }
            }
            .safeAreaInset(edge: .bottom) { progressBar }
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, Spacing.m)
                        .padding(.vertical, Spacing.xs)
                        .background(.thinMaterial, in: Capsule())
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .sheet(item: $popup) { WordPopupSheet(model: $0) }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                if let shareItems { ShareSheet(items: shareItems) }
            }
        }
        .task { model.start() }
        .onDisappear { model.cancel() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.xs) {
                sourceMenu
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                targetMenu
            }
            Picker("document.mode", selection: $mode) {
                Text("document.mode.bilingual").tag(Mode.bilingual)
                Text("document.mode.translation").tag(Mode.translation)
                Text("document.mode.original").tag(Mode.original)
            }
            .pickerStyle(.segmented)
            if environment.budget.isThrottled, model.phase == .translating {
                Label("device.hot", systemImage: "thermometer.high")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let engine = model.engine {
                EngineLabel(engine: engine)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if mode != .translation, !model.paragraphs.isEmpty {
                Label("translate.words.title", systemImage: "hand.tap")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, Spacing.s)
    }

    private var sourceMenu: some View {
        Menu {
            Button {
                model.setSource(nil)
            } label: {
                Label("language.auto", systemImage: model.source == nil ? "checkmark" : "")
            }
            ForEach(sortedLanguages) { language in
                Button(language.displayName) { model.setSource(language) }
            }
        } label: {
            chip(model.source == nil
                 ? (model.detected.map { Text("language.detected \($0.displayName)") } ?? Text("language.auto"))
                 : Text(verbatim: model.source?.displayName ?? ""))
        }
        .accessibilityIdentifier("document.source")
    }

    private var targetMenu: some View {
        Menu {
            ForEach(sortedLanguages) { language in
                Button(language.displayName) { model.setTarget(language) }
            }
        } label: {
            chip(Text(verbatim: model.target.displayName))
        }
        .accessibilityIdentifier("document.target")
    }

    private func chip(_ text: Text) -> some View {
        text
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xs)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
    }

    private var sortedLanguages: [Language] {
        catalog.languages.sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .opening:
            status(ProgressView(), "document.reading")
        case .empty:
            status(Image(systemName: "doc.text.magnifyingglass"), "document.empty")
        case .failed:
            status(Image(systemName: "exclamationmark.triangle"), "document.failed")
        case .unsupported:
            status(Image(systemName: "exclamationmark.triangle"), "translate.unsupported")
            paragraphList
        case .needsDownload(let engine):
            downloadCard(engine)
            paragraphList
        default:
            paragraphList
        }
    }

    private func status(_ icon: some View, _ text: LocalizedStringKey) -> some View {
        VStack(spacing: Spacing.s) {
            icon.font(.largeTitle).foregroundStyle(.secondary)
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xl)
    }

    private func downloadCard(_ engine: Engine) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("translate.needsDownload \(model.effectiveSource?.displayName ?? model.target.displayName)")
                .font(.headline)
            Text(engine == .mlKit ? "translate.needsDownload.mlKit" : "translate.needsDownload.detail")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("action.download") { model.downloadAndContinue() }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: Radius.card))
    }

    private var paragraphList: some View {
        ForEach(model.paragraphs) { paragraph in
            if paragraph.id == 0 || model.paragraphs[paragraph.id - 1].page != paragraph.page {
                Text("document.page \(paragraph.page)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, Spacing.s)
            }
            row(paragraph)
        }
    }

    @ViewBuilder
    private func row(_ paragraph: DocumentTranslateModel.Paragraph) -> some View {
        Group {
            switch mode {
            case .original:
                originalText(paragraph)
            case .translation:
                translationText(paragraph)
            case .bilingual:
                if sizeClass == .regular {
                    HStack(alignment: .top, spacing: Spacing.m) {
                        originalText(paragraph).frame(maxWidth: .infinity, alignment: .topLeading)
                        translationText(paragraph).frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        originalText(paragraph)
                        translationText(paragraph)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.s)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .contextMenu {
            actions(for: paragraph)
        } preview: {
            Text(verbatim: paragraph.translation ?? paragraph.original).padding()
        }
    }

    /// The original with every word as a link; the link opens the dictionary popup instead of a URL.
    private func originalText(_ paragraph: DocumentTranslateModel.Paragraph) -> some View {
        Text(DocumentWordLinks.linked(paragraph.original, language: model.effectiveSource))
            .font(mode == .original ? .body : .callout)
            .foregroundStyle(mode == .original ? .primary : .secondary)
            .tint(mode == .original ? .primary : .secondary)
            .environment(\.openURL, OpenURLAction { url in
                guard let word = DocumentWordLinks.word(from: url) else { return .systemAction }
                openDictionary(word)
                return .handled
            })
            .accessibilityHint(Text("translate.words.hint"))
    }

    private func openDictionary(_ word: String) {
        let languages = (source: model.effectiveSource, target: model.target)
        popup = WordLookupModel(term: word, registry: environment.registry, vocabulary: environment.vocabulary) { languages }
    }

    @ViewBuilder
    private func translationText(_ paragraph: DocumentTranslateModel.Paragraph) -> some View {
        if let translation = paragraph.translation {
            Text(verbatim: translation)
                .font(.body)
                .textSelection(.enabled)
        } else if paragraph.failed {
            Text("translate.failed").font(.callout).foregroundStyle(.red)
        } else {
            Text(verbatim: "…").font(.body).foregroundStyle(.tertiary)
                .accessibilityLabel(Text("translate.translating"))
        }
    }

    @ViewBuilder
    private func actions(for paragraph: DocumentTranslateModel.Paragraph) -> some View {
        Button {
            UIPasteboard.general.string = paragraph.original
            show("translate.copied")
        } label: { Label("document.copyOriginal", systemImage: "doc.on.doc") }
        if let translation = paragraph.translation {
            Button {
                UIPasteboard.general.string = translation
                show("translate.copied")
            } label: { Label("document.copyTranslation", systemImage: "doc.on.doc.fill") }
            Button {
                speech.speak(translation, language: model.target)
            } label: { Label("action.speak", systemImage: "speaker.wave.2") }
            if let pair = model.pair {
                Button {
                    environment.vocabulary.save(term: paragraph.original, meaning: translation, pair: pair)
                    show("vocabulary.saved")
                } label: { Label("vocabulary.save", systemImage: "bookmark") }
            }
        }
    }

    // MARK: - Progress and sharing

    @ViewBuilder
    private var progressBar: some View {
        if model.phase == .translating || model.phase == .downloading || model.phase == .cancelled {
            HStack(spacing: Spacing.s) {
                ProgressView(value: Double(model.pagesTranslated), total: Double(max(model.pageCount, 1)))
                Text("document.progress \(model.pagesTranslated) \(model.pageCount)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                if model.phase == .cancelled {
                    Button("document.resume") { model.resume() }.font(.footnote.weight(.semibold))
                } else {
                    Button("action.cancel") { model.cancel() }.font(.footnote.weight(.semibold))
                }
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(.bar)
        }
    }

    private var shareMenu: some View {
        Menu {
            // The last PDF format the user picked comes first.
            ForEach(pdfFormats, id: \.self) { format in
                Button { share(format) } label: {
                    Label(format == .bilingualPDF ? "document.export.bilingualPDF" : "document.export.translationPDF",
                          systemImage: format == .bilingualPDF ? "doc.richtext" : "doc.text")
                }
            }
            Button { share(.text) } label: { Label("document.export.text", systemImage: "text.alignleft") }
            Button {
                UIPasteboard.general.string = DocumentExport.text(model.exportContent)
                show("translate.copied")
            } label: { Label("document.export.copyAll", systemImage: "doc.on.clipboard") }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .accessibilityLabel(Text("action.share"))
        }
        .disabled(!model.hasTranslation)
        .accessibilityIdentifier("document.share")
    }

    private var pdfFormats: [DocumentExport.Format] {
        lastPDFFormat == DocumentExport.Format.translationPDF.rawValue
            ? [.translationPDF, .bilingualPDF] : [.bilingualPDF, .translationPDF]
    }

    private func share(_ format: DocumentExport.Format) {
        if format != .text { lastPDFFormat = format.rawValue }
        let content = model.exportContent
        let pageFormat = String(localized: "document.page %lld")
        let labels = DocumentExport.Labels(page: { String(format: pageFormat, $0) })
        Task {
            if let url = try? await DocumentExport.write(content, format: format, labels: labels) {
                shareItems = [url]
            }
        }
    }

    private func show(_ message: LocalizedStringKey) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { toast = nil }
        }
    }
}
