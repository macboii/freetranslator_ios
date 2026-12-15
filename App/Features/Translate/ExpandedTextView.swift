import SwiftUI
import SwiftData
import FTCore

/// Full-screen, large text to show the person you are talking to.
struct ExpandedTextView: View {
    let item: ExpandedText
    @Environment(\.dismiss) private var dismiss
    @Environment(SpeechSynthesizer.self) private var speech

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(item.text)
                    .font(.system(.largeTitle, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.layoutDirection, item.language.layoutDirection)
                    .padding(Spacing.l)
                    .accessibilityIdentifier("expanded.text")
            }
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.close") { dismiss() }
                        .accessibilityIdentifier("expanded.close")
                }
                if speech.canSpeak(item.language) {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            speech.toggle(item.text, language: item.language)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                        }
                        .accessibilityLabel(Text("action.speak"))
                    }
                }
            }
        }
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// The last few translations, shown when the input is empty so they are one tap away.
struct RecentTranslations: View {
    @Environment(TranslateModel.self) private var model
    @Query(sort: \TranslationRecord.updatedAt, order: .reverse) private var records: [TranslationRecord]

    var body: some View {
        let recent = Array(records.prefix(3))
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("translate.recent")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, Spacing.xs)
                ForEach(Array(recent.enumerated()), id: \.element.id) { index, record in
                    if index > 0 { Divider() }
                    Button {
                        model.load(sourceText: record.sourceText,
                                   source: Language(record.sourceLanguage),
                                   target: Language(record.targetLanguage))
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(record.sourceText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text(record.translatedText)
                                .font(.body)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.vertical, Spacing.xs)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }
}

#Preview {
    ExpandedTextView(item: ExpandedText(text: "Where is the nearest subway station?", language: .english))
        .environment(SpeechSynthesizer())
}
