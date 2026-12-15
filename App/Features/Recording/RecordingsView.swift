import SwiftUI
import SwiftData
import AVFoundation
import FTCore

/// Saved recordings and the way to start a new one (F27).
struct RecordingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \RecordingItem.createdAt, order: .reverse) private var items: [RecordingItem]
    @State private var session: RecordingSessionModel?
    @State private var showNotice = false
    @State private var translateWhileRecording = true
    @State private var picker: LanguagePickerView.Side?
    @State private var showLowStorage = false

    @AppStorage("recording.noticeShown") private var noticeShown = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // Same chips as the translate screen; remembered for recordings only.
                    HStack(spacing: Spacing.xs) {
                        languageChip(recordingSource?.displayName ?? String(localized: "language.auto"), id: "recording.source") {
                            picker = .source
                        }
                        Button {
                            if let spoken = recordingSource {
                                setRecording(source: recordingTarget, target: spoken)
                            }
                        } label: {
                            Image(systemName: "arrow.left.arrow.right").frame(width: 36, height: 44)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(recordingSource == nil || !translateWhileRecording ? Color.secondary : Color.accentColor)
                        .disabled(recordingSource == nil || !translateWhileRecording)
                        .accessibilityLabel(Text("action.swap"))
                        languageChip(recordingTarget.displayName, id: "recording.target") { picker = .target }
                            .opacity(translateWhileRecording ? 1 : 0.4)
                            .disabled(!translateWhileRecording)
                    }
                    .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.s, bottom: Spacing.xs, trailing: Spacing.s))
                    Toggle("recording.translate", isOn: $translateWhileRecording)
                    Button {
                        if !RecordingStore.hasRoomForLongRecording {
                            showLowStorage = true
                        } else if noticeShown {
                            begin()
                        } else {
                            showNotice = true
                        }
                    } label: {
                        Label("recording.start", systemImage: "record.circle")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .accessibilityIdentifier("recording.start")
                } footer: {
                    Text("recording.footer")
                }
                if !items.isEmpty {
                    Section("recording.saved") {
                        ForEach(items) { item in
                            NavigationLink {
                                RecordingDetailView(item: item)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.body.weight(.semibold))
                                    Text(verbatim: "\(item.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(RecordingExport.timestamp(item.duration))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button("action.delete", systemImage: "trash", role: .destructive) {
                                    environment.recordings.delete(item)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("recording.list")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("action.close") { dismiss() } }
            }
            .onAppear {
                recordingSource = environment.preferences.recordingSource
                recordingTarget = environment.preferences.recordingTarget ?? Preferences.userLanguage()
            }
            .sheet(item: $picker) { side in
                LanguagePickerView(side: side, custom: .init(source: recordingSource, target: recordingTarget) { chosen in
                    switch side {
                    case .source: setRecording(source: chosen, target: recordingTarget)
                    case .target: if let chosen { setRecording(source: recordingSource, target: chosen) }
                    }
                })
            }
            .fullScreenCover(item: $session) { model in
                RecordingSessionView(model: model) { item in
                    // Second pass: the whole file again, AI correction, then translation.
                    RecordingPostProcessor.shared.process(item, environment: environment)
                }
            }
            .alert("recording.lowStorage.title", isPresented: $showLowStorage) {
                Button("action.cancel", role: .cancel) {}
                Button("recording.lowStorage.continue") {
                    if noticeShown { begin() } else { showNotice = true }
                }
            } message: {
                Text("recording.lowStorage.detail")
            }
            .alert("recording.notice.title", isPresented: $showNotice) {
                Button("action.ok") {
                    noticeShown = true
                    begin()
                }
            } message: {
                Text("recording.notice.detail")
            }
        }
    }

    /// Recording languages live apart from the translate screen (user request 2026-12-15).
    @State private var recordingSource: Language?
    @State private var recordingTarget: Language = Preferences.userLanguage()

    /// Auto detect starts in the user's language and switches when the speech is another one.
    private var sourceLanguage: Language { recordingSource ?? Preferences.userLanguage() }

    /// Same rules as the translate screen: picking the other side's language swaps when the spoken
    /// language was chosen; in auto detect the target stays as picked.
    private func setRecording(source: Language?, target: Language?) {
        var source = source
        var target = target ?? recordingTarget
        if let spoken = source, spoken == target {
            if picker == .target || recordingSource == nil {
                source = recordingTarget == spoken ? nil : recordingTarget
            } else {
                target = recordingSource ?? Preferences.partner(of: spoken)
            }
        }
        recordingSource = source
        recordingTarget = target
        environment.preferences.recordingSource = source
        environment.preferences.recordingTarget = target
    }

    private func languageChip(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xxs) {
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
            }
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func begin() {
        let source = sourceLanguage
        let detects = recordingSource == nil
        // Translate into the chosen target; when that is the language being spoken, its partner
        // (never "Korean → Korean").
        let target: Language? = !translateWhileRecording ? nil
            : recordingTarget != source ? recordingTarget
            : (detects ? Preferences.partner(of: source) : nil)
        let dictation = environment.makeDictation(ending: .manual)
        if detects { dictation.autoLanguageCandidates = Self.candidates(source: source, translate: translate) }
        // Auto detect hears the spoken language and the translation language at once, so speech mixing
        // them (Korean with English) is written in each language. Same limits as voice input.
        let roomy = ProcessInfo.processInfo.physicalMemory >= 5 * 1_073_741_824
        if detects, roomy, !environment.budget.isThrottled {
            let other = target.flatMap { $0 != source ? $0 : nil } ?? Preferences.partner(of: source)
            dictation.simultaneousLanguages = [source, other]
        }
        let model = RecordingSessionModel(source: source, target: target, dictation: dictation,
                                          registry: environment.registry, store: environment.recordings,
                                          detectsLanguage: detects)
        let environment = environment
        model.budget = { environment.budget }
        session = model
    }
}

extension RecordingsView {
    /// Languages a speaker is likely to use: what we start with, the user's own, recent ones, English.
    static func candidates(source: Language, translate: TranslateModel) -> [Language] {
        var result: [Language] = []
        for language in [source, Preferences.userLanguage(), translate.detected, translate.target, .english, .korean]
            .compactMap({ $0 }) where !result.contains(language) {
            result.append(language)
        }
        return Array(result.prefix(4))
    }
}

extension RecordingSessionModel: Identifiable {}

/// A saved recording: playback from any sentence, editing, AI notes, and export.
struct RecordingDetailView: View {
    let item: RecordingItem
    @Environment(AppEnvironment.self) private var environment
    @State private var player: RecordingPlayer?
    @State private var editing: RecordingSegment?
    @State private var editText = ""
    @State private var summarizing = false
    @State private var summaryFailed = false
    @State private var exportURLs: [URL] = []
    @State private var confirmDeleteAudio = false
    @State private var addingLanguage = false
    @State private var shownLanguage: String?
    @State private var download: RecordingTranslator.NeedsDownload?
    @State private var popup: WordLookupModel?

    var body: some View {
        ScrollViewReader { proxy in
            list
                .onChange(of: player?.currentSegmentID) { _, id in
                    guard let id, player?.isPlaying == true else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
        }
        .safeAreaInset(edge: .bottom) {
            if let player {
                RecordingPlayerBar(player: player)
            } else if !item.inProgress {
                Label("player.noAudio", systemImage: "waveform.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.s)
                    .background(.bar)
            }
        }
        .onAppear {
            if player == nil, let url = environment.recordings.audioURL(for: item) {
                let player = RecordingPlayer(url: url, title: item.title, segments: item.segments)
                player.loadDuration()
                self.player = player
            }
        }
        .onDisappear { player?.stop() }
    }

    /// The language version on screen: the one picked last, else the main translation.
    private var currentLanguage: String? {
        let languages = item.translationLanguages
        if let shown = shownLanguage ?? item.shownLanguage, languages.contains(shown) { return shown }
        return languages.first
    }

    /// One chip per language version, "+" to add one; long-press an added one to remove it.
    private var languageChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                ForEach(item.translationLanguages, id: \.self) { code in
                    let selected = code == currentLanguage
                    Button(Language(code).displayName) {
                        shownLanguage = code
                        item.shownLanguage = code
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, Spacing.s)
                    .frame(minHeight: 36)
                    .background(selected ? Color.accentColor : Color(.tertiarySystemFill), in: Capsule())
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .buttonStyle(.plain)
                    .contextMenu {
                        if item.extraLanguages.contains(code) {
                            Button("recording.removeLanguage", systemImage: "trash", role: .destructive) { remove(code) }
                        }
                    }
                    .accessibilityIdentifier("recording.language.\(code)")
                }
                Button { addingLanguage = true } label: {
                    Label("recording.addLanguage", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Spacing.s)
                        .frame(minHeight: 36)
                        .background(Color(.tertiarySystemFill), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recording.addLanguage")
            }
            .padding(.vertical, Spacing.xxs)
        }
        .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.m, bottom: Spacing.xs, trailing: Spacing.m))
        .listRowBackground(Color.clear)
    }

    private func add(_ code: String) {
        guard code != item.sourceLanguage, !item.translationLanguages.contains(code) else {
            shownLanguage = code
            return
        }
        if item.targetLanguage == item.sourceLanguage {
            item.targetLanguage = code          // translation was off: this becomes the main one
        } else {
            item.extraLanguages.append(code)
        }
        shownLanguage = code
        item.shownLanguage = code
        Task { await translateAll(only: code) }
    }

    private func remove(_ code: String) {
        item.extraLanguages.removeAll { $0 == code }
        var segments = item.segments
        for index in segments.indices { segments[index].setTranslation(nil, in: code, primary: item.targetLanguage) }
        item.segments = segments
        if shownLanguage == code { shownLanguage = nil }
        if item.shownLanguage == code { item.shownLanguage = nil }
    }

    private func translateAll(only code: String? = nil) async {
        download = await RecordingTranslator.translateRemaining(item, language: code, registry: environment.registry,
                                                                context: environment.recordings.context)
    }

    private var retranscribeLanguages: [Language] {
        var result: [Language] = []
        for language in [Language(item.sourceLanguage), Language(item.targetLanguage), Preferences.userLanguage(), .english, .korean]
        where !result.contains(language) {
            result.append(language)
        }
        return result
    }

    /// Where the transcript stands: being redone from the file, AI-corrected, or live captions only.
    @ViewBuilder
    private var passRow: some View {
        switch RecordingPostProcessor.shared.phase(of: item) {
        case .waiting?, .transcribing(0)?:
            Label("recording.pass.transcribing", systemImage: "waveform").foregroundStyle(.secondary)
        case .transcribing(let progress)?:
            ProgressView(value: progress) {
                Label("recording.pass.transcribing", systemImage: "waveform").font(.subheadline)
            }
        case .correcting?:
            Label("recording.pass.correcting", systemImage: "sparkles").foregroundStyle(.secondary)
        case .translating?:
            Label("recording.pass.translating", systemImage: "character.bubble").foregroundStyle(.secondary)
        case .reviewing?:
            Label("recording.pass.reviewing", systemImage: "sparkles").foregroundStyle(.secondary)
        case .failed?:
            Label("recording.pass.failed", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case nil:
            if item.secondPassNote != nil {
                Label("recording.pass.failed", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            } else if item.transcriptPass == 0, !item.inProgress, !item.segments.isEmpty {
                Label("recording.pass.live", systemImage: "captions.bubble").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var list: some View {
        List {
            Section {
                LabeledContent("recording.length", value: RecordingExport.timestamp(item.duration))
                LabeledContent("recording.languages",
                               value: "\(Language(item.sourceLanguage).displayName) → \(Language(item.targetLanguage).displayName)")
                if environment.recordings.audioURL(for: item) != nil {
                    LabeledContent("recording.audioSize",
                                   value: ByteCountFormatter.string(fromByteCount: environment.recordings.audioSize(for: item), countStyle: .file))
                }
                passRow
            }
            summarySection
            let bookmarks = item.segments.filter(\.bookmarked)
            if !bookmarks.isEmpty {
                Section("recording.bookmarks") {
                    ForEach(bookmarks) { segment in
                        Button { play(from: segment) } label: { SegmentRow(segment: segment, showsTranslation: false) }
                            .buttonStyle(.plain)
                    }
                }
            }
            if !item.translationLanguages.isEmpty || environment.recordings.audioURL(for: item) != nil || !item.segments.isEmpty {
                languageChips
            }
            Section("recording.transcript") {
                ForEach(item.segments) { segment in
                    // A tap on a word opens the dictionary; anywhere else plays from this sentence.
                    SegmentRow(segment: segment, showsTranslation: currentLanguage != nil,
                               translation: currentLanguage.map { segment.translation(in: $0, primary: item.targetLanguage) },
                               wordLinks: true)
                        .contentShape(Rectangle())
                        .onTapGesture { play(from: segment) }
                        .accessibilityAddTraits(.isButton)
                        .environment(\.openURL, OpenURLAction { url in
                            guard let word = DocumentWordLinks.word(from: url) else { return .systemAction }
                            openDictionary(word, in: segment)
                            return .handled
                        })
                    .id(segment.id)
                    .listRowBackground(player?.currentSegmentID == segment.id && (player?.currentTime ?? 0) > 0
                                       ? Color.accentColor.opacity(0.15) : nil)
                    .swipeActions {
                        Button("result.edit", systemImage: "pencil") {
                            editText = segment.original
                            editing = segment
                        }
                        .tint(.blue)
                        if let heard = segment.heard {
                            // Undo the AI correction: back to what the recognizer wrote.
                            Button("recording.revert", systemImage: "arrow.uturn.backward") {
                                var segments = item.segments
                                if let index = segments.firstIndex(where: { $0.id == segment.id }) {
                                    segments[index].original = heard
                                    segments[index].heard = nil
                                    segments[index].clearTranslations()
                                    item.segments = segments
                                    Task {
                                        await RecordingTranslator.translateRemaining(item, registry: environment.registry,
                                                                                     context: environment.recordings.context)
                                    }
                                }
                            }
                            .tint(.orange)
                        }
                    }
                }
            }
        }
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("recording.export", systemImage: "square.and.arrow.up") { export() }
                    if environment.recordings.audioURL(for: item) != nil {
                        // Transcribe the file again, in the detected language or another one.
                        Menu("recording.retranscribe", systemImage: "text.badge.checkmark") {
                            ForEach(retranscribeLanguages, id: \.self) { language in
                                Button(language.displayName) {
                                    RecordingPostProcessor.shared.process(item, language: language, environment: environment)
                                }
                            }
                        }
                        .disabled(RecordingPostProcessor.shared.isBusy(item))
                    }
                    if environment.recordings.audioURL(for: item) != nil {
                        Button("recording.deleteAudio", systemImage: "waveform.slash", role: .destructive) {
                            confirmDeleteAudio = true
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(Text("action.more"))
            }
        }
        .sheet(isPresented: Binding(get: { !exportURLs.isEmpty }, set: { if !$0 { exportURLs = [] } })) {
            ShareSheet(items: exportURLs)
        }
        .alert("result.edit", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("result.edit", text: $editText)
            Button("action.cancel", role: .cancel) {}
            Button("action.done") {
                guard let segment = editing else { return }
                var segments = item.segments
                if let index = segments.firstIndex(where: { $0.id == segment.id }) {
                    segments[index].original = editText
                    // Every language version of this sentence is translated again.
                    segments[index].clearTranslations()
                    item.segments = segments
                    Task { await translateAll() }
                }
            }
        }
        .sheet(item: $popup) { WordPopupSheet(model: $0) }
        .sheet(isPresented: $addingLanguage) {
            LanguagePickerView(side: .target, custom: .init(source: Language(item.sourceLanguage),
                                                             target: Language(currentLanguage ?? item.targetLanguage)) { chosen in
                if let chosen { add(chosen.code) }
            })
        }
        .alert("recording.needsDownload", isPresented: Binding(get: { download != nil }, set: { if !$0 { download = nil } })) {
            Button("voice.download") {
                guard let needed = download, let engine = environment.registry.engine(needed.engine) else { return }
                download = nil
                Task {
                    try? await engine.prepare(needed.pair)
                    await translateAll()
                }
            }
            Button("action.cancel", role: .cancel) {}
        } message: {
            if let needed = download {
                Text("recording.needsDownload.detail \(needed.pair.target.displayName)")
            }
        }
        .confirmationDialog("recording.deleteAudio", isPresented: $confirmDeleteAudio, titleVisibility: .visible) {
            Button("recording.deleteAudio", role: .destructive) {
                player?.stop()
                player = nil
                environment.recordings.deleteAudio(of: item)
            }
        } message: {
            Text("recording.deleteAudio.detail")
        }
        .task {
            // A recording whose second pass never ran (app closed right after stopping, or an older
            // version) gets it now; otherwise sentences left untranslated are finished here.
            if item.transcriptPass == 0, item.secondPassNote == nil, !item.inProgress,
               environment.recordings.audioURL(for: item) != nil, !RecordingPostProcessor.shared.isBusy(item) {
                RecordingPostProcessor.shared.process(item, environment: environment)
                return
            }
            // Sentences left untranslated when recording stopped are finished here too.
            if !item.inProgress {
                await RecordingTranslator.translateRemaining(item, registry: environment.registry,
                                                             context: environment.recordings.context)
            }
        }
        .task(id: RecordingPostProcessor.shared.isBusy(item)) {
            // Summaries are made in the foreground after recording ends (and after the second pass
            // has replaced the live captions), including recordings that finished in the background.
            if item.summary == nil, !item.inProgress, !RecordingPostProcessor.shared.isBusy(item),
               RecordingSummarizer.canSummarize, !item.segments.isEmpty {
                summarize()
            }
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        if let summary = item.summary {
            Section {
                Text(summary.summary)
                if !summary.keyPoints.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("recording.keyPoints").font(.footnote.weight(.semibold))
                        ForEach(summary.keyPoints, id: \.self) { Text("• \($0)") }
                    }
                }
                if !summary.actionItems.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text("recording.actionItems").font(.footnote.weight(.semibold))
                        ForEach(summary.actionItems, id: \.self) { Label($0, systemImage: "circle") }
                    }
                }
            } header: {
                Text("recording.summary")
            } footer: {
                Text("recording.summary.source")
            }
        } else if RecordingSummarizer.canSummarize, !item.segments.isEmpty {
            Section {
                Button {
                    summarize()
                } label: {
                    if summarizing {
                        ProgressView()
                    } else {
                        Label("recording.summarize", systemImage: "sparkles")
                    }
                }
                .disabled(summarizing)
                if summaryFailed { Text("refine.failed").font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }

    /// The word's language is the sentence's own (mixed recordings); meanings follow the usual rules.
    private func openDictionary(_ word: String, in segment: RecordingSegment) {
        let languages = (source: Optional(Language(segment.language ?? item.sourceLanguage)),
                         target: Language(currentLanguage ?? item.targetLanguage))
        popup = WordLookupModel(term: word, registry: environment.registry, vocabulary: environment.vocabulary) { languages }
    }

    private func play(from segment: RecordingSegment) {
        player?.play(from: segment)
    }

    private func summarize() {
        summarizing = true
        summaryFailed = false
        Task {
            do {
                item.summary = try await RecordingSummarizer.summarize(item)
            } catch {
                summaryFailed = true
            }
            summarizing = false
        }
    }

    private func export() {
        exportURLs = (try? RecordingExport.files(for: item, audio: environment.recordings.audioURL(for: item),
                                                 language: currentLanguage)) ?? []
    }
}

/// System share sheet for several files at once.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
