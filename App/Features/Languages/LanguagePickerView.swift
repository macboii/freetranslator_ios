import SwiftUI
import FTCore

/// Searchable language list grouped by what works right now (F9).
struct LanguagePickerView: View {
    enum Side: String, Identifiable {
        case source, target
        var id: String { rawValue }
    }

    let side: Side
    /// Picking for another screen (recording) instead of the translate screen: its current pair and
    /// what to do with the choice. Nil: the translate screen's languages.
    var custom: Custom?

    struct Custom {
        var source: Language?
        var target: Language
        var choose: (Language?) -> Void
    }

    @Environment(TranslateModel.self) private var model
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private let catalog = LanguageCatalog.planned

    var body: some View {
        NavigationStack {
            List {
                if side == .source, query.isEmpty {
                    Section {
                        row(nil)
                    }
                }
                if query.isEmpty, !recent.isEmpty {
                    Section("languages.recent") {
                        ForEach(recent) { row($0) }
                    }
                }
                if let readiness {
                    section("languages.ready", languages: filtered.filter { readiness[$0] == .ready })
                    section("languages.needsDownload", languages: filtered.filter { readiness[$0] == .needsDownload })
                } else {
                    // Only on a cold first open; the cache is warmed at launch.
                    Section {
                        ForEach(0..<8, id: \.self) { _ in Text("languages.search").redacted(reason: .placeholder) }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text("languages.search"))
            .navigationTitle(side == .source ? "languages.source" : "languages.target")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.cancel") { dismiss() }
                }
            }
            .task { await environment.readiness.load(side: side, anchor: anchor, includeAnchor: anchorIsGuess) }
        }
        .presentationDragIndicator(.visible)
    }

    private var anchor: Language {
        if let custom { return side == .source ? custom.target : (custom.source ?? .korean) }
        // Same fallback as the launch warm-up, so the picker opens on a warm cache.
        return side == .source ? model.target
            : (model.effectiveSource ?? (model.target == .korean ? .english : .korean))
    }

    /// Choosing a target in auto detect: the source is only a guess, so no language is left out.
    private var anchorIsGuess: Bool {
        guard side == .target else { return false }
        return custom.map { $0.source == nil } ?? model.isAutoDetect
    }

    private var readiness: [Language: PairStatus]? {
        environment.readiness.readiness(side: side, anchor: anchor, includeAnchor: anchorIsGuess)
    }

    private var selected: Language? {
        if let custom { return side == .source ? custom.source : custom.target }
        return side == .source ? (model.isAutoDetect ? nil : model.effectiveSource) : model.target
    }

    private var recent: [Language] {
        environment.preferences.recentLanguages.filter { catalog.entry(for: $0) != nil }
    }

    private var filtered: [Language] {
        let all = catalog.languages.sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
        guard !query.isEmpty else { return all }
        return all.filter {
            $0.displayName.localizedCaseInsensitiveContains(query)
                || $0.code.localizedCaseInsensitiveContains(query)
                || (Locale(identifier: "en").localizedString(forIdentifier: $0.code) ?? "")
                    .localizedCaseInsensitiveContains(query)
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, languages: [Language]) -> some View {
        if !languages.isEmpty {
            Section(title) {
                ForEach(languages) { row($0) }
            }
        }
    }

    private func row(_ language: Language?) -> some View {
        Button {
            choose(language)
        } label: {
            HStack {
                if let language {
                    Text(language.displayName)
                    if readiness?[language] == .needsDownload {
                        Spacer()
                        Image(systemName: "arrow.down.circle")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel(Text("languages.needsDownload"))
                    }
                } else {
                    Label("language.auto", systemImage: "wand.and.sparkles")
                }
                Spacer()
                if language == selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel(Text("languages.selected"))
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("language.\(language?.code ?? "auto")")
    }

    private func choose(_ language: Language?) {
        if let custom {
            custom.choose(language)
            dismiss()
            return
        }
        switch side {
        case .source: model.setSource(language)
        case .target: if let language { model.setTarget(language) }
        }
        dismiss()
    }
}

#Preview {
    let environment = AppEnvironment(isUITesting: true)
    LanguagePickerView(side: .target)
        .environment(environment)
        .environment(environment.translate)
}
