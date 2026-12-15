import SwiftUI
import FTCore

/// Main result card plus the engine comparison list under it (F1, F14).
struct ResultSection: View {
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Binding var expandedText: ExpandedText?
    @State private var copiedTrigger = 0
    @State private var showCopied = false

    var body: some View {
        VStack(spacing: Spacing.s) {
            switch model.phase {
            case .idle:
                EmptyView()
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
                if let result = model.result, let engine = model.resultEngine {
                    resultCard(result, engine: engine)
                    if model.isComparisonOpen {
                        ComparisonList()
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
            }
        }
        .overlay(alignment: .top) {
            if showCopied {
                Label("translate.copied", systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.xs)
                    .background(.regularMaterial, in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .accessibilityIdentifier("toast.copied")
            }
        }
        .sensoryFeedback(.success, trigger: copiedTrigger)
    }

    private var targetLanguage: Language { model.target }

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
                ShareLink(item: text) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("action.share"))
                IconButton(systemImage: "arrow.up.left.and.arrow.down.right", label: "action.expand") {
                    expandedText = ExpandedText(text: text, language: targetLanguage)
                }
                .accessibilityIdentifier("expand")
                Spacer(minLength: 0)
                if model.canFavorite {
                    IconButton(systemImage: model.isFavorite ? "star.fill" : "star",
                               label: model.isFavorite ? "action.unfavorite" : "action.favorite",
                               tint: model.isFavorite ? .yellow : .accentColor) {
                        model.toggleFavorite()
                    }
                    .accessibilityIdentifier("favorite")
                    .sensoryFeedback(.selection, trigger: model.isFavorite)
                }
            }
            .padding(.horizontal, -Spacing.s)
            Divider()
            HStack(spacing: Spacing.xs) {
                Text(engine.displayName)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityIdentifier("result.engine")
                Spacer(minLength: Spacing.xs)
                if model.canCompare {
                    compareButton
                }
            }
        }
        .card()
    }

    private var compareButton: some View {
        Button {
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
            Text("translate.needsDownload.detail")
                .font(.subheadline)
                .foregroundStyle(.secondary)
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
        withAnimation { showCopied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { showCopied = false }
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
            Text(item.engine.displayName)
                .font(.footnote)
                .foregroundStyle(.secondary)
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
                    .accessibilityIdentifier("compare.use.\(item.engine.accessibilityID)")
                }
                .padding(.horizontal, -Spacing.s)
            }
        }
        .padding(.vertical, Spacing.s)
        .sensoryFeedback(.selection, trigger: model.resultEngine)
    }
}
