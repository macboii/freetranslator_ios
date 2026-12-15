import SwiftUI
import SwiftData
import FTCore

/// Saved words and phrases (F7). Phrases are "my phrasebook": tap to show large and speak.
struct VocabularyView: View {
    enum Kind: String, CaseIterable { case phrases, words, lookups }

    @Environment(AppEnvironment.self) private var environment
    @Environment(SpeechSynthesizer.self) private var speech
    @Query(sort: \VocabItem.createdAt, order: .reverse) private var items: [VocabItem]
    @Query(sort: \VocabFolder.createdAt) private var folders: [VocabFolder]
    @Query(sort: \LookupRecord.lookedUpAt, order: .reverse) private var lookups: [LookupRecord]
    @State private var popup: WordLookupModel?
    @State private var kind: Kind = .phrases
    @State private var folder: VocabFolder?
    @State private var query = ""
    @State private var reviewing: [VocabItem]?
    @State private var expanded: ExpandedText?
    @State private var newFolderName = ""
    @State private var showNewFolder = false

    var body: some View {
        NavigationStack {
            Group {
                list
            }
            .navigationTitle("tab.vocabulary")
            .navigationBarTitleDisplayMode(.inline)
            .contentMargins(.top, Spacing.xs, for: .scrollContent)
            .toolbar { toolbar }
            .fullScreenCover(item: Binding(get: { reviewing.map(ReviewDeck.init) }, set: { if $0 == nil { reviewing = nil } })) { deck in
                ReviewView(items: deck.items)
            }
            .fullScreenCover(item: $expanded) { ExpandedTextView(item: $0) }
            .sheet(item: $popup) { WordPopupSheet(model: $0) }

            .alert("vocabulary.folder.new", isPresented: $showNewFolder) {
                TextField("vocabulary.folder.name", text: $newFolderName)
                Button("action.cancel", role: .cancel) { newFolderName = "" }
                Button("vocabulary.folder.create") {
                    guard !newFolderName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                    folder = environment.vocabulary.makeFolder(named: newFolderName)
                    newFolderName = ""
                }
            }
        }
    }

    private var visible: [VocabItem] {
        items.filter { item in
            item.isPhrase == (kind == .phrases)
                && (folder == nil || item.folder?.id == folder?.id)
                && (query.isEmpty || item.term.localizedCaseInsensitiveContains(query)
                    || item.meaning.localizedCaseInsensitiveContains(query))
        }
    }

    /// Every word looked up (lookup field or word tap), newest first; tap to reopen, swipe to save.
    @ViewBuilder
    private var lookupRows: some View {
        let rows = lookups.filter { query.isEmpty || $0.term.localizedCaseInsensitiveContains(query)
            || $0.meaning.localizedCaseInsensitiveContains(query) }
        if rows.isEmpty {
            Text("vocabulary.noLookups").foregroundStyle(.secondary)
        }
        ForEach(rows) { record in
            let pair = LanguagePair(source: Language(record.sourceLanguage), target: Language(record.targetLanguage))
            let saved = environment.vocabulary.contains(term: record.term, pair: pair)
            Button {
                popup = WordLookupModel(term: record.term, registry: environment.registry,
                                        vocabulary: environment.vocabulary) { (pair.source, pair.target) }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.term).font(.body.weight(.semibold))
                        Text(record.meaning).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: saved ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(saved ? Color.accentColor : Color.secondary)
                        .accessibilityLabel(Text(saved ? "vocabulary.saved" : "vocabulary.save"))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .leading) {
                if !saved {
                    Button("vocabulary.save", systemImage: "bookmark") {
                        environment.vocabulary.save(term: record.term, meaning: record.meaning, pair: pair, isPhrase: false)
                    }
                    .tint(.accentColor)
                }
            }
            .swipeActions(edge: .trailing) {
                Button("action.delete", systemImage: "trash", role: .destructive) {
                    environment.vocabulary.deleteLookup(record)
                }
            }
        }
    }

    private var dueCount: Int {
        let now = Date.now
        return items.filter { $0.nextReviewAt <= now && (folder == nil || $0.folder?.id == folder?.id) }.count
    }

    private var list: some View {
        List {
            // The dictionary lookup is always on top; the search field below finds saved words.
            Section {
                WordLookupPanel()
                    .listRowInsets(EdgeInsets(top: Spacing.xs, leading: 0, bottom: Spacing.xs, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            if items.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Label("vocabulary.empty.title", systemImage: "bookmark").font(.headline)
                        Text("vocabulary.empty.detail").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, Spacing.xs)
                }
            } else {
            Section {
                reviewButton
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                Picker("vocabulary.kind", selection: $kind) {
                    Text("vocabulary.kind.phrases").tag(Kind.phrases)
                    Text("vocabulary.kind.words").tag(Kind.words)
                    Text("vocabulary.kind.lookups").tag(Kind.lookups)
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            if kind == .lookups {
                lookupRows
            } else if visible.isEmpty {
                Text(kind == .phrases ? "vocabulary.noPhrases" : "vocabulary.noWords")
                    .foregroundStyle(.secondary)
            }
            ForEach(kind == .lookups ? [] : visible) { item in
                Button {
                    expanded = ExpandedText(text: item.meaning, language: Language(item.targetLanguage))
                } label: {
                    VocabRow(item: item)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("action.delete", systemImage: "trash", role: .destructive) {
                        environment.vocabulary.delete(item)
                    }
                }
                .contextMenu {
                    Button("action.speak", systemImage: "speaker.wave.2") {
                        speech.speak(item.meaning, language: Language(item.targetLanguage))
                    }
                    Menu("vocabulary.folder.move") {
                        Button("vocabulary.folder.none") { item.folder = nil }
                        ForEach(folders) { target in
                            Button(target.name) { item.folder = target }
                        }
                    }
                }
            }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        // Saved-word search stays tucked away (pull down to reveal) so it is not confused with
        // the lookup field at the top.
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: Text("vocabulary.search"))
        // Matches drop down while typing; when nothing is saved under that word, say so and offer a lookup.
        .searchSuggestions { suggestions }
    }

    private struct Match: Identifiable {
        let id: String
        let term: String
        let meaning: String
        let language: Language
    }

    private var matches: [Match] {
        let saved = items.filter { $0.term.localizedCaseInsensitiveContains(query) || $0.meaning.localizedCaseInsensitiveContains(query) }
            .map { Match(id: "v\($0.id)", term: $0.term, meaning: $0.meaning, language: Language($0.targetLanguage)) }
        let lookedUp = lookups.filter { $0.term.localizedCaseInsensitiveContains(query) || $0.meaning.localizedCaseInsensitiveContains(query) }
            .filter { record in !saved.contains { $0.term.caseInsensitiveCompare(record.term) == .orderedSame } }
            .map { Match(id: "l\($0.id)", term: $0.term, meaning: $0.meaning, language: Language($0.targetLanguage)) }
        return Array((saved + lookedUp).prefix(8))
    }

    @ViewBuilder
    private var suggestions: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty {
            let found = matches
            ForEach(found) { match in
                Button {
                    expanded = ExpandedText(text: match.meaning, language: match.language)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(match.term).font(.body.weight(.semibold))
                        Text(match.meaning).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .accessibilityIdentifier("vocabulary.match")
            }
            if found.isEmpty {
                Label(items.isEmpty && lookups.isEmpty ? "vocabulary.search.empty" : "vocabulary.search.none \(term)",
                      systemImage: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("vocabulary.search.none")
            }
            Button {
                let translate = environment.translate
                let model = WordLookupModel(term: term, registry: environment.registry,
                                            vocabulary: environment.vocabulary) { (nil, translate.target) }
                popup = model
            } label: {
                Label("vocabulary.search.lookup \(term)", systemImage: "character.book.closed")
            }
            .accessibilityIdentifier("vocabulary.search.lookup")
        }
    }

    private var reviewButton: some View {
        Button {
            reviewing = environment.vocabulary.dueItems(folder: folder)
        } label: {
            HStack {
                Image(systemName: "rectangle.on.rectangle.angled")
                Text(dueCount > 0 ? "vocabulary.review.start \(dueCount)" : "vocabulary.review.none")
                Spacer()
                if dueCount > 0 { Image(systemName: "chevron.right") }
            }
            .font(.headline)
            .padding(Spacing.m)
            .frame(minHeight: 56)
            .background(dueCount > 0 ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .foregroundStyle(dueCount > 0 ? Color.white : Color.secondary)
        }
        .buttonStyle(.plain)
        .disabled(dueCount == 0)
        .accessibilityIdentifier("vocabulary.review")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if folders.isEmpty {
                // No folders yet: one tap makes the first one.
                Button("vocabulary.folder.new", systemImage: "folder.badge.plus") { showNewFolder = true }
                    .accessibilityIdentifier("vocabulary.folder.new")
            } else {
            Menu {
                Picker("vocabulary.folder", selection: $folder) {
                    Text("vocabulary.folder.all").tag(VocabFolder?.none)
                    ForEach(folders) { Text($0.name).tag(Optional($0)) }
                }
                Button("vocabulary.folder.new", systemImage: "folder.badge.plus") { showNewFolder = true }
            } label: {
                Label(folder?.name ?? String(localized: "vocabulary.folder.all"), systemImage: "folder.badge.plus")
            }
            }
        }
    }
}

private struct ReviewDeck: Identifiable {
    let items: [VocabItem]
    var id: String { items.map(\.id.uuidString).joined() }
}

private struct VocabRow: View {
    let item: VocabItem
    @State private var expanded = false
    @State private var termCut = false
    @State private var meaningCut = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            ClampedText(text: item.term, lineLimit: 4, expanded: expanded, isTruncated: $termCut)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ClampedText(text: item.meaning, lineLimit: 6, expanded: expanded, isTruncated: $meaningCut)
                .font(.body)
            if termCut || meaningCut {
                MoreLessButton(expanded: $expanded)
            }
            if let name = item.folder?.name {
                Label(name, systemImage: "folder")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}
