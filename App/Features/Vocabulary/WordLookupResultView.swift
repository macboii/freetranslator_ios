import SwiftUI
import UIKit
import FTCore

/// The dictionary-style result for one word (F7), shared by the vocabulary lookup field and the
/// word-tap popup: word and pronunciation, engine meanings, AI senses, an editable meaning,
/// Apple Dictionary, save.
struct WordLookupResultView: View {
    let model: WordLookupModel
    @Environment(SpeechSynthesizer.self) private var speech
    @State private var hasDictionary = false
    @State private var dictionaryTerm: DictionaryTerm?
    @State private var savedTrigger = 0

    var body: some View {
        Group {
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
                        header(pair: pair)
                        if let typed = model.correctedFrom {
                            // Looked up with the spelling fixed; one tap goes back to what was typed.
                            VStack(alignment: .leading, spacing: 2) {
                                Text("lookup.corrected \(model.lookedUpTerm)").font(.subheadline)
                                Button("lookup.asTyped \(typed)") { model.lookUpAsTyped() }
                                    .font(.subheadline.weight(.semibold))
                                    .buttonStyle(.borderless)
                                    .accessibilityIdentifier("lookup.asTyped")
                            }
                        }
                        candidates
                        definition
                        meaningEditor
                        if hasDictionary { dictionaryButton }
                        saveButton
                    }
                    .padding(Spacing.s)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                }
            }
        }
        .task(id: model.lookedUpTerm) {
            let term = model.lookedUpTerm
            // Only checks that a definition exists; the dictionary content is never read or stored.
            hasDictionary = !term.isEmpty && UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: term)
        }
        .sheet(item: $dictionaryTerm) { DictionaryView(term: $0.term).ignoresSafeArea() }
        .sensoryFeedback(.success, trigger: savedTrigger)
    }

    private func header(pair: LanguagePair) -> some View {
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

    private var candidates: some View {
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
    private var definition: some View {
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

    private var meaningEditor: some View {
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

    private var dictionaryButton: some View {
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

    private var saveButton: some View {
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
}

/// A word tapped in a translated sentence, looked up in a sheet (F7).
struct WordPopupSheet: View {
    @State var model: WordLookupModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                WordLookupResultView(model: model)
                    .padding(Spacing.m)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("lookup.popup.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.close") { dismiss() } }
            }
            .task { if model.phase == .idle { model.lookUp() } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

extension WordLookupModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

struct DictionaryTerm: Identifiable {
    let term: String
    var id: String { term }
}

/// Apple's built-in dictionary for a term. Shown as-is; nothing is read or saved by the app.
struct DictionaryView: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
