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
        case .failed?:
            Label("recording.pass.failed", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        case nil:
            if item.transcriptPass == 0, !item.inProgress, !item.segments.isEmpty {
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
            Section("recording.transcript") {
                ForEach(item.segments) { segment in
                    Button { play(from: segment) } label: {
                        SegmentRow(segment: segment, showsTranslation: item.sourceLanguage != item.targetLanguage)
                    }
                    .buttonStyle(.plain)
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
                                    segments[index].translation = nil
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
                    item.segments = segments
                }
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
        exportURLs = (try? RecordingExport.files(for: item, audio: environment.recordings.audioURL(for: item))) ?? []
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
