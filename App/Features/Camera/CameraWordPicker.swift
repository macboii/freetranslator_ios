import SwiftUI
import FTCore

/// Text the camera saw, split into words: tap one to see its dictionary meaning right here (F5 + F7).
struct CameraWordPicker: View {
    let text: String
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @Environment(\.dismiss) private var dismiss
    @State private var lookup: WordLookupModel?

    private let detector = LanguageDetector(candidates: LanguageCatalog.planned.languages)

    /// The camera's source setting, or the language detected in this piece of text.
    private var source: Language {
        if !translate.isAutoDetect, let source = translate.effectiveSource { return source }
        return detector.detect(text) ?? .english
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .environment(\.layoutDirection, source.layoutDirection)
                    Label("camera.words.pick", systemImage: "hand.tap")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    FlowLayout(spacing: Spacing.xs) {
                        ForEach(SourceWordsStrip.words(in: text, language: source), id: \.self) { word in
                            Button { open(word) } label: {
                                Text(word)
                                    .font(.body.weight(.medium))
                                    .padding(.horizontal, Spacing.s)
                                    .frame(minHeight: 40)
                                    .background(lookup?.term == word ? Color.accentColor.opacity(0.25)
                                                                     : Color(.tertiarySystemFill), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("camera.word.\(word)")
                        }
                    }
                    .environment(\.layoutDirection, source.layoutDirection)
                    if let lookup {
                        WordLookupResultView(model: lookup)
                    }
                }
                .padding(Spacing.m)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("lookup.popup.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.close") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func open(_ word: String) {
        let pair = (source: Optional(source), target: translate.target)
        let model = WordLookupModel(term: word, registry: environment.registry, vocabulary: environment.vocabulary) { pair }
        lookup = model
        model.lookUp()
    }
}

/// Identifiable wrapper for presenting the picker.
struct PickedText: Identifiable {
    let text: String
    var id: String { text }
}
