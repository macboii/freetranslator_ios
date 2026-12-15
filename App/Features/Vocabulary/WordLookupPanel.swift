import SwiftUI
import UIKit
import TipKit
import FTCore

/// Always-visible word lookup at the top of the vocabulary screen (F7).
struct WordLookupPanel: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @Environment(SpeechSynthesizer.self) private var speech
    @State private var model: WordLookupModel?
    @State private var dictation: Dictation?
    @State private var picker: LanguagePickerView.Side?
    @State private var listenAfterPicking = false
    @State private var micSupported = true
    @State private var showUnsupported = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            TipView(LookupTip())
            languageRow
            inputRow
            if let model, model.phase != .idle { WordLookupResultView(model: model) }
        }
        .onAppear(perform: setUp)
        .sheet(item: $picker) { LanguagePickerView(side: $0) }
        .onChange(of: picker) { old, side in
            if old == .target, side == nil { model?.meaningOverride = translate.target }
            guard side == nil, listenAfterPicking else { return }
            listenAfterPicking = false
            if !translate.isAutoDetect { listen() }
        }
        .task(id: translate.effectiveSource) { await checkMic() }
        .modifier(OptionalDictationAlert(dictation: dictation, onRetry: listen))
        .alert(Text("voice.unsupportedLanguage \(translate.effectiveSource?.displayName ?? "")"), isPresented: $showUnsupported) {
            Button("voice.changeLanguage") { picker = .source }
            Button("action.close", role: .cancel) {}
        } message: {
            if let source = translate.effectiveSource, SpeechLocale.mightNeedDictationLanguage(source) {
                Text("voice.unsupportedLanguage.dictationHint")
            }
        }
    }

    // MARK: Input

    private var languageRow: some View {
        HStack(spacing: Spacing.xs) {
            Button { picker = .source } label: {
                chip(translate.isAutoDetect ? String(localized: "language.auto") : translate.effectiveSource?.displayName ?? "")
            }
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            Button { picker = .target } label: { chip((model?.meaningOverride ?? model?.userLanguage ?? translate.target).displayName) }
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
                Button { model?.clear() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("action.clear"))
            }
            if let dictation {
                // Dimmed, not hidden, when this language cannot be heard here.
                MicStopButton(dictation: dictation, idleSize: 36) { if micSupported { micTapped() } else { showUnsupported = true } }
                    .opacity(micSupported || dictation.isActive ? 1 : 0.35)
                    .padding(.trailing, Spacing.xxs)
                    .accessibilityIdentifier("lookup.mic")
            }
        }
        .padding(.leading, Spacing.s)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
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
        dictation = environment.makeDictation(ending: .manual)
    }

    private func search() {
        LookupTip().invalidate(reason: .actionPerformed)
        focused = false
        model?.lookUp()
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
    let onRetry: () -> Void
    func body(content: Content) -> some View {
        if let dictation { content.dictationFailureAlert(dictation, onRetry: onRetry) } else { content }
    }
}
