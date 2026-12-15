import SwiftUI
import UniformTypeIdentifiers
import TipKit
import FTCore

/// The pinned entry bar: text input, camera, file, recording and conversation. Voice input lives in the input card.
struct EntryButtons: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    /// Moves focus to the input so the keyboard opens.
    let onTranslate: () -> Void
    @State private var conversation: ConversationModel?
    @State private var showCamera = false
    @State private var showRecordings = false
    @State private var showFileImporter = false
    @State private var document: DocumentTranslateModel?

    private var dictation: Dictation { environment.dictation }

    var body: some View {
        HStack(alignment: .top) {
            Spacer()
            entry(title: "entry.textVoice", icon: TextVoiceIcon(), prominent: true, id: "entry.translate") {
                dictation.cancel()
                onTranslate()
            }
            Spacer()
            entry(title: "camera.title", systemImage: "camera.viewfinder", prominent: false, id: "entry.camera") {
                dictation.cancel()
                speech.stop()
                showCamera = true
            }
            Spacer()
            entry(title: "document.title", systemImage: "doc.text", prominent: false, id: "entry.document") {
                dictation.cancel()
                speech.stop()
                showFileImporter = true
            }
            Spacer()
            entry(title: "recording.title", systemImage: "waveform.badge.mic", prominent: false, id: "entry.recording") {
                dictation.cancel()
                speech.stop()
                showRecordings = true
            }
            Spacer()
            entry(title: "conversation.title", systemImage: "bubble.left.and.bubble.right.fill",
                  prominent: false, id: "entry.conversation") {
                ConversationTip().invalidate(reason: .actionPerformed)
                dictation.cancel()
                speech.stop()
                conversation = environment.makeConversation()
            }
            Spacer()
        }
        .fullScreenCover(item: $conversation) { model in
            ConversationView(model: model)
                .appleTranslationHost(environment.appleBridge, id: "conversation")
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView()
                .appleTranslationHost(environment.appleBridge, id: "camera")
        }
        .sheet(isPresented: $showRecordings) {
            RecordingsView()
                .appleTranslationHost(environment.appleBridge, id: "recordings")
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: Self.documentTypes) { result in
            guard case .success(let url) = result else { return }
            let document = DocumentTranslateModel(url: url, target: model.target, registry: environment.registry)
            document.budget = { environment.budget }
            self.document = document
        }
        .fullScreenCover(item: $document) { document in
            DocumentTranslateView(model: document)
                .appleTranslationHost(environment.appleBridge, id: "document")
        }
    }

    private func entry(title: LocalizedStringKey, systemImage: String, prominent: Bool, id: String,
                       action: @escaping () -> Void) -> some View {
        entry(title: title, icon: Image(systemName: systemImage), prominent: prominent, id: id, action: action)
    }

    private func entry(title: LocalizedStringKey, icon: some View, prominent: Bool, id: String,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                icon
                    .font(.title3)
                    .frame(width: 52, height: 52)
                    .background(prominent ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                                in: Circle())
                    .foregroundStyle(prominent ? Color.white : Color.accentColor)
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(.plain)
        // The pinned bar must stay one row at every text size; VoiceOver still reads the full label.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier(id)
    }
}

/// Half a bold "T", half a microphone: the entry for typing or speaking.
private struct TextVoiceIcon: View {
    var body: some View {
        HStack(spacing: 3) {
            Text(verbatim: "T")
                .font(.system(size: 20, weight: .heavy))
            Capsule().frame(width: 1.5, height: 18).opacity(0.7)
            Image(systemName: "mic.fill")
                .font(.system(size: 15, weight: .semibold))
        }
        .accessibilityHidden(true)
    }
}

/// Voice input inside the input card (F3). Auto detect asks for the spoken language first, then listens.
struct MicButton: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Binding var picker: LanguagePickerView.Side?
    @State private var voiceSupported = true
    @State private var showUnsupported = false

    private var dictation: Dictation { environment.dictation }

    var body: some View {
        Group {
            // Never hidden (user feedback 2026-12-15: "the mic keeps disappearing"): dimmed when this
            // language cannot be heard here, and a tap says why and what to do.
            MicStopButton(dictation: dictation, action: voiceSupported ? voiceTapped : { showUnsupported = true })
                .opacity(voiceSupported || dictation.isActive ? 1 : 0.35)
                .accessibilityIdentifier("entry.voice")
        }
        // Streams into the input a character at a time instead of whole word groups at once.
        .task(id: dictation.text) {
            guard dictation.isActive else { return }
            let target = dictation.text
            let kept = LiveCaptionTyping.commonPrefix(model.inputText, target)
            if kept.count != model.inputText.count { model.inputText = kept }
            // Stops the moment listening ends: finishLive has set the whole text and must not be overwritten.
            while model.inputText.count < target.count, dictation.isActive, model.isLive {
                model.inputText = LiveCaptionTyping.next(shown: model.inputText, target: target)
                try? await Task.sleep(for: .milliseconds(LiveCaptionTyping.tickMilliseconds))
                if Task.isCancelled { return }
            }
        }
        .task(id: model.effectiveSource) {
            guard let source = model.effectiveSource, !model.isAutoDetect else {
                voiceSupported = true
                return
            }
            voiceSupported = await dictation.availability(for: source) != .unsupported
        }
        .onChange(of: dictation.isActive) { _, active in
            model.isLive = active
            if active { VoiceTip().invalidate(reason: .actionPerformed) }
        }
        .dictationFailureAlert(dictation, onRetry: startListening)
        .alert(Text("voice.unsupportedLanguage \(model.effectiveSource?.displayName ?? "")"), isPresented: $showUnsupported) {
            Button("voice.listenAuto") {
                model.setSource(nil)
                voiceSupported = true
                startListening()
            }
            Button("voice.changeLanguage") { picker = .source }
            Button("action.close", role: .cancel) {}
        } message: {
            if let source = model.effectiveSource, SpeechLocale.mightNeedDictationLanguage(source) {
                Text("voice.unsupportedLanguage.dictationHint")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // Back from iOS Settings (a dictation language may have been added): check again.
            Task {
                guard let source = model.effectiveSource, !model.isAutoDetect else { return }
                voiceSupported = await dictation.availability(for: source) != .unsupported
            }
        }
    }

    private func voiceTapped() {
        if dictation.isActive {
            dictation.stop()
            return
        }
        // Auto detect listens at once (device bug 2026-12-15: asking first looked like a dead button):
        // in the last detected language or the user's own, switching if the speech is another language.
        startListening()
    }

    private func startListening() {
        let source = model.effectiveSource ?? Preferences.userLanguage()
        // Auto detect: switch on its own if the speech turns out to be another language.
        dictation.autoLanguageCandidates = model.isAutoDetect ? RecordingsView.candidates(source: source, translate: model) : []
        // Auto detect hears the user's language and its partner at once (e.g. Korean + English), so
        // English is not written down as Hangul. 4 GB devices listen in one language.
        let user = Preferences.userLanguage()
        let roomy = ProcessInfo.processInfo.physicalMemory >= 5 * 1_073_741_824
        var pair: [Language] = []
        for language in [source, user, Preferences.partner(of: user)] where !pair.contains(language) && pair.count < 2 {
            pair.append(language)
        }
        dictation.simultaneousLanguages = model.isAutoDetect && roomy ? pair : []
        speech.stop()
        model.clear()
        dictation.start(language: source) { text in
            model.finishLive(with: text)
            Task {
                await model.waitForTranslation()
                if environment.preferences.autoSpeak, let result = model.result {
                    speech.speak(result, language: model.target)
                }
            }
        }
    }
}

extension EntryButtons {
    /// PDF first (F16); plain text formats are cheap to support alongside.
    static let documentTypes: [UTType] = [.pdf, .plainText, .rtf] + [UTType(filenameExtension: "md")].compactMap { $0 }
}

extension DocumentTranslateModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

extension ConversationModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

/// Tips on the translate screen, shown one at a time in this order.
@MainActor
enum HomeTips {
    static let group = TipGroup(.ordered) {
        VoiceTip()
        CompareTip()
    }
}
