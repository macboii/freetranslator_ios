import SwiftUI
import UIKit
import FTCore

/// Always-visible word lookup at the top of the vocabulary screen (F7).
struct WordLookupPanel: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @Environment(SpeechSynthesizer.self) private var speech
    @State private var model: WordLookupModel?
    @State private var dictation: Dictation?
    @State private var picker: LanguagePickerView.Side?
    @State private var dictionaryTerm: DictionaryTerm?
    @State private var hasDictionary = false
    @State private var savedTrigger = 0
    @State private var listenAfterPicking = false
    @State private var micSupported = true
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            languageRow
            inputRow
            if let model, model.phase != .idle { result(model) }
        }
        .onAppear(perform: setUp)
        .sheet(item: $picker) { LanguagePickerView(side: $0) }
        .sheet(item: $dictionaryTerm) { DictionaryView(term: $0.term).ignoresSafeArea() }
        .onChange(of: picker) { _, side in
            guard side == nil, listenAfterPicking else { return }
            listenAfterPicking = false
            if !translate.isAutoDetect { listen() }
        }
        .task(id: translate.effectiveSource) { await checkMic() }
        .sensoryFeedback(.success, trigger: savedTrigger)
        .modifier(OptionalDictationAlert(dictation: dictation))
    }

    // MARK: Input

    private var languageRow: some View {
        HStack(spacing: Spacing.xs) {
            Button { picker = .source } label: {
                chip(translate.isAutoDetect ? String(localized: "language.auto") : translate.effectiveSource?.displayName ?? "")
            }
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            Button { picker = .target } label: { chip(translate.target.displayName) }
            Spacer()
        }
        .buttonStyle(.plain)
    }

    private var inputRow: some View {
        HStack(spacing: Spacing.xs) {
            ZStack(alignment: .leading) {
                TextField("lookup.placeholder", text: Binding(get: { model?.term ?? "" }, set: { model?.term = $0 }))
                    .font(.title3)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { search() }
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("lookup.input")
                if dictation?.isActive == true, (dictation?.text ?? "").isEmpty {
                    ListeningIndicator().background(Color(.secondarySystemGroupedBackground))
                }
            }
            if !(model?.term ?? "").isEmpty {
                Button { model?.clear(); hasDictionary = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("action.clear"))
            }
            if micSupported {
                IconButton(systemImage: dictation?.isActive == true ? "stop.fill" : "mic.fill", label: "voice.title",
                           tint: dictation?.isActive == true ? .red : .accentColor) { micTapped() }
                    .accessibilityIdentifier("lookup.mic")
            }
        }
        .padding(.leading, Spacing.s)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }

    // MARK: Result

    @ViewBuilder
    private func result(_ model: WordLookupModel) -> some View {
        switch model.phase {
        case .idle:
            EmptyView()
        case .looking:
            Text(model.term).font(.title3).redacted(reason: .placeholder)
        case .failed:
            Label("translate.failed", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case .done:
            if let pair = model.pair {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    header(model, pair: pair)
                    candidates(model)
                    definition(model)
                    meaningEditor(model)
                    if hasDictionary { dictionaryButton(model) }
                    saveButton(model)
                }
                .padding(Spacing.s)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
    }

    private func header(_ model: WordLookupModel, pair: LanguagePair) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(model.lookedUpTerm)
                .font(.title2.weight(.bold))
                .environment(\.layoutDirection, pair.source.layoutDirection)
            if speech.canSpeak(pair.source) {
                IconButton(systemImage: "speaker.wave.2.fill", label: "action.speak") {
                    speech.toggle(model.lookedUpTerm, language: pair.source)
                }
            }
            Spacer()
        }
    }

    private func candidates(_ model: WordLookupModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("lookup.candidates").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(model.candidates) { candidate in
                Button { model.choose(candidate.text) } label: {
                    HStack(alignment: .top, spacing: Spacing.xs) {
                        Image(systemName: model.meaning == candidate.text ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(candidate.text).font(.body.weight(.semibold))
                            HStack(spacing: Spacing.xs) {
                                ForEach(candidate.engines, id: \.self) { EngineLabel(engine: $0) }
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lookup.candidate")
            }
        }
    }

    @ViewBuilder
    private func definition(_ model: WordLookupModel) -> some View {
        switch model.definition {
        case .hidden, .failed:
            EmptyView()
        case .loading:
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("lookup.ai.title").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                Text(verbatim: "1. ———— 2. ————").redacted(reason: .placeholder)
            }
        case .ready(let partOfSpeech, let senses):
            let formatted = WordLookupModel.format(partOfSpeech: partOfSpeech, senses: senses)
            Button { model.chooseDefinition() } label: {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    HStack {
                        Label("lookup.ai.title", systemImage: "sparkles").font(.footnote.weight(.semibold))
                        Spacer()
                        Image(systemName: model.meaning == formatted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Color.accentColor)
                    }
                    if !partOfSpeech.isEmpty {
                        Text(partOfSpeech).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    ForEach(Array(senses.enumerated()), id: \.offset) { index, sense in
                        Text(verbatim: "\(index + 1). \(sense)").font(.body)
                    }
                    // Labelled as AI so it is never mistaken for dictionary content.
                    Text("lookup.ai.source").font(.caption).foregroundStyle(.tertiary)
                }
                .padding(Spacing.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.control))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lookup.definition")
        }
    }

    private func meaningEditor(_ model: WordLookupModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("lookup.meaning").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            TextField("lookup.meaning.placeholder", text: Binding(get: { model.meaning }, set: {
                model.meaning = $0
                model.meaningChanged()
            }), axis: .vertical)
            .lineLimit(1...4)
            .padding(Spacing.s)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: Radius.control))
            .accessibilityIdentifier("lookup.meaning")
        }
    }

    private func dictionaryButton(_ model: WordLookupModel) -> some View {
        Button { dictionaryTerm = DictionaryTerm(term: model.lookedUpTerm) } label: {
            HStack {
                Image(systemName: "book")
                VStack(alignment: .leading, spacing: 2) {
                    Text("lookup.appleDictionary").font(.body.weight(.semibold))
                    Text("lookup.appleDictionary.detail").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("lookup.dictionary")
    }

    private func saveButton(_ model: WordLookupModel) -> some View {
        Button {
            model.save()
            savedTrigger += 1
        } label: {
            Label(model.isSaved ? "vocabulary.saved" : "lookup.save",
                  systemImage: model.isSaved ? "bookmark.fill" : "bookmark")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!model.canSave)
        .accessibilityIdentifier("lookup.save")
    }

    private func chip(_ title: String) -> some View {
        HStack(spacing: Spacing.xxs) {
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, Spacing.s)
        .frame(minHeight: 34)
        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
    }

    // MARK: Actions

    private func setUp() {
        guard model == nil else { return }
        let translateModel = translate
        model = WordLookupModel(registry: environment.registry, vocabulary: environment.vocabulary) {
            (translateModel.isAutoDetect ? nil : translateModel.effectiveSource, translateModel.target)
        }
        dictation = environment.makeDictation()
    }

    private func search() {
        focused = false
        model?.lookUp()
        let term = model?.term.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Only checks that a definition exists; the dictionary content is never read or stored.
        hasDictionary = !term.isEmpty && UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: term)
    }

    private func micTapped() {
        guard let dictation else { return }
        if dictation.isActive {
            dictation.stop()
            return
        }
        if translate.isAutoDetect {
            listenAfterPicking = true
            picker = .source
            return
        }
        listen()
    }

    private func listen() {
        guard let dictation, let source = translate.effectiveSource else { return }
        speech.stop()
        focused = false
        dictation.start(language: source) { text in
            model?.term = text
            search()
        }
    }

    private func checkMic() async {
        guard let dictation, let source = translate.effectiveSource, !translate.isAutoDetect else {
            micSupported = true
            return
        }
        micSupported = await dictation.availability(for: source) != .unsupported
    }
}

/// The failure alert, once the panel's dictation exists.
private struct OptionalDictationAlert: ViewModifier {
    let dictation: Dictation?
    func body(content: Content) -> some View {
        if let dictation { content.dictationFailureAlert(dictation) } else { content }
    }
}

private struct DictionaryTerm: Identifiable {
    let term: String
    var id: String { term }
}

/// Apple's built-in dictionary for a term. Shown as-is; nothing is read or saved by the app.
private struct DictionaryView: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
