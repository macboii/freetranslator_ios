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
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView()
        }
        .sheet(isPresented: $showRecordings) {
            RecordingsView()
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: Self.documentTypes) { result in
            guard case .success(let url) = result else { return }
            let document = DocumentTranslateModel(url: url, target: model.target, registry: environment.registry)
            document.budget = { environment.budget }
            self.document = document
        }
        .fullScreenCover(item: $document) { document in
            DocumentTranslateView(model: document)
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
    @State private var waitingForSourceToListen = false
    @State private var voiceSupported = true

    private var dictation: Dictation { environment.dictation }

    var body: some View {
        Group {
            if voiceSupported {
                MicStopButton(dictation: dictation, action: voiceTapped)
                    .accessibilityIdentifier("entry.voice")
            }
        }
        .onChange(of: dictation.text) { _, text in
            if dictation.isActive { model.inputText = text }
        }
        .onChange(of: picker) { _, side in
            guard side == nil, waitingForSourceToListen else { return }
            waitingForSourceToListen = false
            if !model.isAutoDetect { startListening() }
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
    }

    private func voiceTapped() {
        if dictation.isActive {
            dictation.stop()
            return
        }
        // Speech needs a known language; auto detect asks first, then listens right away.
        if model.isAutoDetect {
            waitingForSourceToListen = true
            picker = .source
            return
        }
        startListening()
    }

    private func startListening() {
        guard let source = model.effectiveSource else { return }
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
