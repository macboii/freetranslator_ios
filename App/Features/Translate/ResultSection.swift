import SwiftUI
import TipKit
import FTCore

/// Main result card plus the engine comparison list under it (F1, F14).
struct ResultSection: View {
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Environment(AppEnvironment.self) private var environment
    @Binding var expandedText: ExpandedText?
    @State private var copiedTrigger = 0
    @State private var toast: Toast?
    @State private var editing: EditDraft?
    @State private var refining = false
    @State private var savedTrigger = 0

    enum Toast: Equatable {
        case copied, saved
        var key: LocalizedStringKey { self == .copied ? "translate.copied" : "vocabulary.saved" }
        var id: String { self == .copied ? "toast.copied" : "toast.saved" }
    }

    struct EditDraft: Identifiable {
        var text: String
        let id = UUID()
    }

    var body: some View {
        VStack(spacing: Spacing.s) {
            spellingRow
            switch model.phase {
            case .idle:
                if model.alreadyInTarget {
                    Label("translate.alreadyInTarget \(model.target.displayName)", systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                        .accessibilityIdentifier("result.alreadyInTarget")
                }
            case .translating where model.result == nil:
                placeholderCard
            case .needsDownload(let engine):
                downloadCard(engine)
            case .downloading:
                messageCard("translate.downloading", systemImage: "arrow.down.circle", showsProgress: true)
            case .unsupported:
                messageCard("translate.unsupported", systemImage: "exclamationmark.bubble")
            case .failed where model.result == nil:
                retryCard
            default:
                if let result = model.shownResult, let engine = model.resultEngine {
                    resultCard(result, engine: engine)
                    if model.isComparisonOpen {
                        ComparisonList()
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if let toast {
                Label(toast.key, systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.xs)
                    .background(.regularMaterial, in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .accessibilityIdentifier(toast.id)
            }
        }
        .sensoryFeedback(.success, trigger: copiedTrigger)
        .sensoryFeedback(.success, trigger: savedTrigger)
        .onChange(of: model.result) { _, result in
            guard let result, model.phase == .done else { return }
            AccessibilityNotification.Announcement(result).post()
        }
        .sheet(item: $editing) { draft in
            EditResultSheet(text: draft.text, language: targetLanguage) { model.applyEdit($0) }
        }
        .sheet(isPresented: $refining) {
            if let source = model.effectiveSource, let shown = model.shownResult {
                RefineSheet(model: RefineModel(original: model.inputText, translation: shown,
                                               source: source, target: targetLanguage)) { model.applyRefinement($0) }
            }
        }
    }

    /// The actual direction, which differs from the target chip when the input is already in it.
    private var targetLanguage: Language { model.resultTarget }

    @ViewBuilder
    private var spellingRow: some View {
        switch model.spelling {
        case .suggestion(let fixed)?:
            Button { model.applySpellingSuggestion() } label: {
                Label("lookup.didYouMean \(fixed)", systemImage: "textformat.abc.dottedunderline")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("spelling.suggestion")
        case .corrected(let typed, let fixed)?:
            VStack(alignment: .leading, spacing: 2) {
                Text("translate.corrected \(fixed)").font(.subheadline)
                Button("translate.asTyped \(typed)") { model.translateAsTyped() }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("spelling.asTyped")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case nil:
            EmptyView()
        }
    }

    private func resultCard(_ text: String, engine: Engine) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(targetLanguage.displayName)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(text)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, targetLanguage.layoutDirection)
                .accessibilityIdentifier("result.primary")
                .opacity(model.phase == .translating ? 0.5 : 1)
            HStack(spacing: 0) {
                if speech.canSpeak(targetLanguage) {
                    IconButton(systemImage: speech.speakingText == text ? "stop.fill" : "speaker.wave.2.fill",
                               label: "action.speak") {
                        speech.toggle(text, language: targetLanguage)
                    }
                }
                IconButton(systemImage: "doc.on.doc", label: "action.copy") { copy(text) }
                    .accessibilityIdentifier("copy")
                // One star: saves to Vocabulary and marks the History item a favorite.
                let starred = isStarred(text)
                IconButton(systemImage: starred ? "star.fill" : "star",
                           label: starred ? "action.unfavorite" : "action.favorite",
                           tint: starred ? .yellow : .accentColor) {
                    toggleStar(text, starred: starred)
                }
                .accessibilityIdentifier("favorite")
                .sensoryFeedback(.selection, trigger: starred)
                IconButton(systemImage: "arrow.up.left.and.arrow.down.right", label: "action.expand") {
                    expandedText = ExpandedText(text: text, language: targetLanguage)
                }
                .accessibilityIdentifier("expand")
                Spacer(minLength: 0)
                if RefineModel.isAvailable(for: targetLanguage) {
                    IconButton(systemImage: "wand.and.stars", label: "refine.title") {
                        RefineTip().invalidate(reason: .actionPerformed)
                        refining = true
                    }
                    .accessibilityIdentifier("refine")
                }
                Menu {
                    ShareLink(item: text) { Label("action.share", systemImage: "square.and.arrow.up") }
                    Button("result.edit", systemImage: "pencil") { editing = EditDraft(text: text) }
                        .accessibilityIdentifier("result.edit")
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text("action.more"))
                .accessibilityIdentifier("result.more")
            }
            .padding(.horizontal, -Spacing.s)
            if model.editedResult != nil {
                HStack(spacing: Spacing.xs) {
                    Label("result.edited", systemImage: "pencil")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("result.revert") { model.applyEdit("") }
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("result.revert")
                }
            }
            Divider()
            // Long engine names (German, French) drop the compare button to its own line instead of truncating.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.xs) {
                    EngineLabel(engine: engine)
                    Spacer(minLength: Spacing.xs)
                    if model.canCompare { compareButton }
                }
                VStack(alignment: .leading, spacing: Spacing.s) {
                    EngineLabel(engine: engine)
                    if model.canCompare { compareButton }
                }
            }
            .accessibilityElement(children: .contain)
            if model.canCompare, let tip = HomeTips.group.currentTip as? CompareTip {
                TipView(tip)
            } else if RefineModel.isAvailable(for: targetLanguage) {
                TipView(RefineTip())
            }
        }
        .card()
    }

    private var compareButton: some View {
        Button {
            CompareTip().invalidate(reason: .actionPerformed)
            model.toggleComparison()
        } label: {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: "square.stack.3d.up")
                Text("compare.count \(model.compareCount)")
                Image(systemName: model.isComparisonOpen ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: 36)
            .background(model.isComparisonOpen ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
            .foregroundStyle(model.isComparisonOpen ? Color.white : Color.accentColor)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("compare.button")
        .accessibilityHint(Text("compare.hint"))
    }

    private var placeholderCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(targetLanguage.displayName).font(.footnote)
            Text("translate.placeholder.result").font(.title2)
        }
        .redacted(reason: .placeholder)
        .card()
        .accessibilityLabel(Text("translate.translating"))
    }

    private func downloadCard(_ engine: Engine) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Label {
                Text("translate.needsDownload \(missingLanguageName)")
            } icon: {
                Image(systemName: "arrow.down.circle")
            }
            .font(.headline)
            Text(engine == .mlKit ? "translate.needsDownload.mlKit" : "translate.needsDownload.detail")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.downloadRequiredData()
            } label: {
                Text("action.download")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("download")
        }
        .card()
    }

    private var missingLanguageName: String {
        let source = model.effectiveSource
        if let source, source != .english, source != .korean { return source.displayName }
        return model.target.displayName
    }

    private var retryCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Label("translate.failed", systemImage: "exclamationmark.triangle")
                .font(.headline)
            Button("action.retry") { model.translateNow() }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("retry")
        }
        .card()
    }

    private func messageCard(_ key: LocalizedStringKey, systemImage: String, showsProgress: Bool = false) -> some View {
        HStack(spacing: Spacing.s) {
            if showsProgress {
                ProgressView()
            } else {
                Image(systemName: systemImage).foregroundStyle(.secondary)
            }
            Text(key).font(.subheadline)
            Spacer()
        }
        .card()
    }

    private func copy(_ text: String) {
        UIPasteboard.general.string = text
        copiedTrigger += 1
        flash(.copied)
    }

    private func isStarred(_ text: String) -> Bool {
        guard let pair = model.resultPair else { return model.isFavorite }
        _ = savedTrigger // re-evaluate after starring
        return model.isFavorite || environment.vocabulary.contains(term: model.inputText, pair: pair)
    }

    private func toggleStar(_ text: String, starred: Bool) {
        guard let pair = model.resultPair else { return }
        environment.vocabulary.setStarred(!starred, term: model.inputText, meaning: text, pair: pair)
        model.setFavorite(!starred)
        savedTrigger += 1
        if !starred { flash(.saved) }
    }

    private func flash(_ kind: Toast) {
        withAnimation { toast = kind }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { if toast == kind { toast = nil } }
        }
    }
}

/// Results from the other ready engines, filled in one by one.
private struct ComparisonList: View {
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("compare.title")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.bottom, Spacing.xs)
            ForEach(Array(model.alternatives.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                row(item)
            }
            if model.hasDownloadableEngines {
                Divider()
                Label("compare.moreAfterDownload", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, Spacing.s)
            }
        }
        .card()
    }

    @ViewBuilder
    private func row(_ item: TranslateModel.Alternative) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            EngineLabel(engine: item.engine)
            switch item.state {
            case .loading:
                Text("translate.placeholder.result")
                    .font(.body)
                    .redacted(reason: .placeholder)
            case .failed:
                Text("compare.failed")
                    .font(.body)
                    .foregroundStyle(.secondary)
            case .done(let text):
                Text(text)
                    .font(.body)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, model.target.layoutDirection)
                    .accessibilityIdentifier("compare.text.\(item.engine.accessibilityID)")
                HStack(spacing: 0) {
                    if speech.canSpeak(model.target) {
                        IconButton(systemImage: "speaker.wave.2", label: "action.speak") {
                            speech.toggle(text, language: model.target)
                        }
                    }
                    IconButton(systemImage: "doc.on.doc", label: "action.copy") {
                        UIPasteboard.general.string = text
                    }
                    Spacer()
                    Button("compare.use") {
                        withAnimation { model.use(item.engine) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.trailing, Spacing.s)
                    .accessibilityIdentifier("compare.use.\(item.engine.accessibilityID)")
                }
                .padding(.horizontal, -Spacing.s)
            }
        }
        .padding(.vertical, Spacing.s)
        .sensoryFeedback(.selection, trigger: model.resultEngine)
    }
}

/// Engine name under a result. ML Kit results carry Google's "powered by Google Translate" badge,
/// unmodified and right next to the text (docs/spikes/S2-mlkit-compliance.md §2).
struct EngineLabel: View {
    let engine: Engine

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(engine.displayName)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
            if engine == .mlKit {
                Image("GoogleTranslateBadge")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 14)
                    .accessibilityLabel(Text(verbatim: "powered by Google Translate"))
                    .accessibilityIdentifier("badge.googleTranslate")
            }
        }
    }
}
