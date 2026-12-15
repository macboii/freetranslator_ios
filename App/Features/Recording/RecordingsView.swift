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
                    HStack {
                        Button { picker = .source } label: {
                            Label(sourceLanguage.displayName, systemImage: "waveform")
                        }
                        if translateWhileRecording {
                            Image(systemName: "arrow.right").foregroundStyle(.secondary).accessibilityHidden(true)
                            Button(translate.target.displayName) { picker = .target }
                        }
                    }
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
            .sheet(item: $picker) { LanguagePickerView(side: $0) }
            .fullScreenCover(item: $session) { model in
                RecordingSessionView(model: model) { _ in }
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

    /// Recording needs a known spoken language; auto detect falls back to the device language.
    private var sourceLanguage: Language {
        if let source = translate.effectiveSource, !translate.isAutoDetect { return source }
        let device = Locale.current.language.languageCode?.identifier ?? "en"
        return LanguageCatalog.planned.languages.first { $0.code == device || $0.code.hasPrefix(device + "-") } ?? .english
    }

    private func begin() {
        let source = sourceLanguage
        let detects = translate.isAutoDetect
        // Auto detect: translate into the user's language (or its partner when that is spoken);
        // never "Korean → Korean".
        let target: Language? = !translateWhileRecording ? nil
            : detects ? RecordingSessionModel.translationTarget(for: source, user: Preferences.userLanguage())
            : (translate.target != source ? translate.target : nil)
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
            // Summaries are made in the foreground after recording ends, including recordings that
            // finished while the app was in the background.
            if item.summary == nil, !item.inProgress, RecordingSummarizer.canSummarize, !item.segments.isEmpty {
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
