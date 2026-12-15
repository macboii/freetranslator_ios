import SwiftUI
import FTCore

/// Live recording screen: elapsed time, always-visible recording mark, sentences with translations.
struct RecordingSessionView: View {
    @State var model: RecordingSessionModel
    let onSaved: (RecordingItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmStop = false
    @State private var title = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollViewReader { proxy in
                    List {
                        ForEach(model.segments) { segment in
                            SegmentRow(segment: segment, showsTranslation: model.isTranslating)
                                .id(segment.id)
                        }
                        if model.pastGuaranteedLength {
                            Label("recording.pastHour", systemImage: "clock.badge.exclamationmark")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        if model.transcriptionStopped {
                            Label("recording.transcriptionStopped", systemImage: "exclamationmark.triangle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        // The sentence being spoken streams in word by word, so the transcript never looks stuck
                        // between sentences; it turns into a normal row once the speaker pauses.
                        if model.state == .recording {
                            LiveCaptionRow(text: model.liveText)
                                .id("live")
                                .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(.plain)
                    .onChange(of: model.segments.count) { _, _ in
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("live", anchor: .bottom) }
                    }
                    .onChange(of: model.liveText) { _, _ in
                        proxy.scrollTo("live", anchor: .bottom)
                    }
                }
                controls
            }
            .navigationTitle("recording.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.cancel", role: .cancel) {
                        model.discard()
                        dismiss()
                    }
                }
            }
            .task { await model.start(title: defaultTitle) }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .alert("recording.stop.title", isPresented: $confirmStop) {
                TextField("recording.name", text: $title)
                Button("action.cancel", role: .cancel) {}
                Button("conversation.save") {
                    if let item = model.finish(title: Self.usableTitle(title) ?? defaultTitle) {
                        onSaved(item)
                    }
                    dismiss()
                }
            }
        }
        .interactiveDismissDisabled()
    }

    /// A typed title, or nil for the default (date and time). A lone Hangul consonant or vowel is
    /// what is left when saving interrupts composition (device bug 2026-12-15: a recording named "ㄴ").
    static func usableTitle(_ typed: String) -> String? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let onlyJamo = trimmed.unicodeScalars.allSatisfy { (0x3131...0x318E).contains($0.value) || (0x1100...0x11FF).contains($0.value) }
        return trimmed.isEmpty || onlyJamo ? nil : trimmed
    }

    private var languageLine: String {
        let pair = "\(model.source.displayName) → \(model.target?.displayName ?? String(localized: "recording.noTranslation"))"
        return model.detectsLanguage ? String(localized: "recording.auto \(pair)") : pair
    }

    private var defaultTitle: String {
        String(localized: "recording.defaultTitle \(Date.now.formatted(date: .abbreviated, time: .shortened))")
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Circle()
                .fill(model.state == .recording ? Color.red : Color.secondary)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text(verbatim: RecordingExport.timestamp(model.elapsed))
                .font(.title2.monospacedDigit().weight(.semibold))
            Text(model.state == .paused ? "recording.paused" : "recording.recording")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            // "Auto · English → Korean"; tap to pin the spoken language by hand.
            Menu {
                ForEach(model.dictation.autoLanguageCandidates.isEmpty ? [model.source]
                        : model.dictation.autoLanguageCandidates, id: \.self) { language in
                    Button(language.displayName) { model.pin(language) }
                }
            } label: {
                Text(verbatim: languageLine)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .accessibilityIdentifier("recording.languages")
        }
        .padding(Spacing.m)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("recording.header")
    }

    @ViewBuilder
    private var controls: some View {
        if case .failed(let message) = model.state {
            Label(message, systemImage: "exclamationmark.triangle").padding(Spacing.m)
        } else {
            HStack(spacing: Spacing.l) {
                Button { model.bookmarkLatest() } label: {
                    Label("recording.bookmark", systemImage: "bookmark").labelStyle(.iconOnly)
                        .font(.title2).frame(width: 56, height: 56)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                }
                .disabled(model.segments.isEmpty)
                Button { model.togglePause() } label: {
                    Image(systemName: model.state == .paused ? "record.circle" : "pause.fill")
                        .font(.title2).frame(width: 56, height: 56)
                        .background(Color(.secondarySystemGroupedBackground), in: Circle())
                }
                .accessibilityLabel(Text(model.state == .paused ? "camera.resume" : "camera.pause"))
                Button { confirmStop = true } label: {
                    Image(systemName: "stop.fill")
                        .font(.title).foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(Color.red, in: Circle())
                }
                .accessibilityLabel(Text("recording.stop"))
                .accessibilityIdentifier("recording.stop")
            }
            .buttonStyle(.plain)
            .padding(.vertical, Spacing.m)
        }
    }
}

struct SegmentRow: View {
    let segment: RecordingSegment
    let showsTranslation: Bool
    /// The language version to show; nil shows the main translation.
    var translation: String?? = nil
    /// Every word of the original is a dictionary link (saved recordings); the host handles `openURL`.
    var wordLinks = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Text(verbatim: RecordingExport.timestamp(segment.start))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if wordLinks {
                    Text(DocumentWordLinks.linked(segment.original, language: segment.language.map(Language.init)))
                        .font(.body)
                        .tint(.primary)
                        .accessibilityHint(Text("translate.words.hint"))
                } else {
                    Text(segment.original).font(.body)
                }
                if segment.isAICorrected {
                    Label("recording.aiCorrected", systemImage: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHint(Text("recording.aiCorrected.hint"))
                }
                if showsTranslation {
                    if let translation = translation ?? segment.translation {
                        Text(translation).font(.body).foregroundStyle(Color.accentColor)
                        if segment.engine == Engine.mlKit.description { EngineLabel(engine: .mlKit) }
                    } else {
                        Text(segment.original).font(.body).redacted(reason: .placeholder)
                    }
                }
            }
            Spacer(minLength: 0)
            if segment.bookmarked {
                Image(systemName: "bookmark.fill").foregroundStyle(.orange)
                    .accessibilityLabel(Text("recording.bookmark"))
            }
        }
        .padding(.vertical, Spacing.xxs)
    }
}

/// The words heard so far in the current sentence, typed out character by character so the caption
/// streams instead of jumping in the word groups the recognizer sends. A revision of earlier words
/// keeps what still matches and retypes the rest; when far behind it catches up faster.
private struct LiveCaptionRow: View {
    let text: String
    @State private var shown = ""
    @State private var cursorOn = true

    var body: some View {
        (Text(shown) + Text(verbatim: cursorOn ? " ▍" : "  ").foregroundStyle(Color.accentColor))
            .font(.body)
            .foregroundStyle(.primary.opacity(0.75))
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .task(id: text) { await typeOut(text) }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(530))
                    cursorOn.toggle()
                }
            }
            .accessibilityLabel(Text(text))
            .accessibilityHidden(text.isEmpty)
    }

    private func typeOut(_ target: String) async {
        let kept = LiveCaptionTyping.commonPrefix(shown, target)
        if kept.count != shown.count { shown = kept }
        while shown.count < target.count {
            shown = LiveCaptionTyping.next(shown: shown, target: target)
            try? await Task.sleep(for: .milliseconds(LiveCaptionTyping.tickMilliseconds))
            if Task.isCancelled { return }
        }
    }
}
