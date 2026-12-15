import SwiftUI
import SwiftData
import TipKit
import FTCore

/// On-device translation history with favorites and search (F8).
struct HistoryView: View {
    let onOpen: () -> Void
    @Environment(TranslateModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var environment
    @Query(sort: \TranslationRecord.updatedAt, order: .reverse) private var records: [TranslationRecord]
    @State private var favoritesOnly = false
    @State private var query = ""
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    ContentUnavailableView("history.empty.title", systemImage: "clock",
                                           description: Text("history.empty.detail"))
                } else {
                    // The filter and the search field stay on screen even when nothing matches,
                    // so the user can always get back.
                    list
                }
            }
            .navigationTitle("tab.history")
            .navigationBarTitleDisplayMode(.inline)
            .contentMargins(.top, Spacing.xs, for: .scrollContent)
            .toolbar {
                if !records.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("history.clear", systemImage: "trash", role: .destructive) {
                                confirmClear = true
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel(Text("action.more"))
                    }
                }
            }
            .confirmationDialog("history.clear.confirm", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("history.clear", role: .destructive) {
                    try? context.delete(model: TranslationRecord.self, where: #Predicate { !$0.isFavorite })
                }
            } message: {
                Text("history.clear.detail")
            }
        }
    }

    private var visible: [TranslationRecord] {
        records.filter { record in
            (!favoritesOnly || record.isFavorite)
                && (query.isEmpty
                    || record.sourceText.localizedCaseInsensitiveContains(query)
                    || record.shownTranslation.localizedCaseInsensitiveContains(query))
        }
    }

    private var list: some View {
        List {
            Section {
                Picker("history.filter", selection: $favoritesOnly) {
                    Text("history.filter.all").tag(false)
                    Text("history.filter.favorites").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("history.filter")
                TipView(SwipeTip())
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if visible.isEmpty {
                Section {
                    Group {
                        if !query.isEmpty {
                            ContentUnavailableView.search(text: query)
                        } else {
                            ContentUnavailableView("history.noFavorites", systemImage: "star",
                                                   description: Text("history.noFavorites.detail"))
                        }
                    }
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("history.noResults")
                }
            }
            ForEach(visible) { record in
                Button {
                    model.load(sourceText: record.sourceText, source: Language(record.sourceLanguage),
                               target: Language(record.targetLanguage))
                    onOpen()
                } label: {
                    HistoryRow(record: record) { toggleStar(record) }
                }
                .buttonStyle(.plain)
                .swipeActions(edge: .trailing) {
                    Button("action.delete", systemImage: "trash", role: .destructive) {
                        context.delete(record)
                    }
                }
                .swipeActions(edge: .leading) {
                    Button(record.isFavorite ? "action.unfavorite" : "action.favorite",
                           systemImage: record.isFavorite ? "star.slash" : "star") {
                        toggleStar(record)
                    }
                    .tint(.yellow)
                }
            }
            if query.isEmpty, HouseAds.ad(for: .historyFooter) != nil {
                Section {
                    HouseAdCard(placement: .historyFooter)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $query, prompt: Text("history.search"))
    }

    /// Same star as the result card: a favorite here is also saved to Vocabulary.
    private func toggleStar(_ record: TranslationRecord) {
        record.isFavorite.toggle()
        environment.vocabulary.setStarred(record.isFavorite, term: record.sourceText, meaning: record.shownTranslation,
                                          pair: LanguagePair(source: Language(record.sourceLanguage),
                                                             target: Language(record.targetLanguage)))
    }
}

private struct HistoryRow: View {
    let record: TranslationRecord
    let onToggleFavorite: () -> Void
    /// Rows are shown in full; long ones fold at 4 + 6 lines with More/Less (user request 2026-12-15).
    @State private var expanded = false
    @State private var sourceCut = false
    @State private var translationCut = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                ClampedText(text: record.sourceText, lineLimit: 4, expanded: expanded, isTruncated: $sourceCut)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ClampedText(text: record.translatedText, lineLimit: 6, expanded: expanded, isTruncated: $translationCut)
                    .font(.body)
                if sourceCut || translationCut {
                    MoreLessButton(expanded: $expanded)
                }
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: "\(Language(record.sourceLanguage).displayName) → \(Language(record.targetLanguage).displayName)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    // ML Kit translations carry Google's badge wherever they are shown.
                    if record.engine == Engine.mlKit.description {
                        Image("GoogleTranslateBadge")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 11)
                            .accessibilityLabel(Text(verbatim: "powered by Google Translate"))
                    }
                }
            }
            Spacer(minLength: 0)
            // Always visible so favoriting does not depend on discovering the swipe.
            Button(action: onToggleFavorite) {
                Image(systemName: record.isFavorite ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(record.isFavorite ? Color.yellow : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            // Borderless keeps this tap separate from the row's own button.
            .buttonStyle(.borderless)
            .sensoryFeedback(.selection, trigger: record.isFavorite)
            .accessibilityLabel(Text(record.isFavorite ? "action.unfavorite" : "action.favorite"))
            .accessibilityIdentifier("history.favorite")
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

#Preview {
    let environment = AppEnvironment(isUITesting: true)
    let context = environment.modelContainer.mainContext
    context.insert(TranslationRecord(sourceText: "가까운 지하철역이 어디인가요?",
                                     translatedText: "Where is the nearest subway station?",
                                     sourceLanguage: "ko", targetLanguage: "en", engine: "appleStandard"))
    return HistoryView(onOpen: {})
        .environment(environment.translate)
        .modelContainer(environment.modelContainer)
}
