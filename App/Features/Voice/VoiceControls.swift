import SwiftUI
import FTCore

/// The big entry buttons under the result: voice input and conversation (camera joins in Phase 3).
struct EntryButtons: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Binding var picker: LanguagePickerView.Side?
    @State private var waitingForSourceToListen = false
    @State private var conversation: ConversationModel?
    @State private var showCamera = false
    @State private var showRecordings = false
    @State private var voiceSupported = true

    private var dictation: Dictation { environment.dictation }

    var body: some View {
        HStack(alignment: .top) {
            Spacer()
            if voiceSupported {
                entry(title: dictation.isActive ? "voice.stop" : "voice.title",
                      systemImage: dictation.isActive ? "stop.fill" : "mic.fill",
                      prominent: true, id: "entry.voice", action: voiceTapped)
                    .sensoryFeedback(.impact(weight: .light), trigger: dictation.isActive)
                Spacer()
            }
            entry(title: "camera.title", systemImage: "camera.viewfinder", prominent: false, id: "entry.camera") {
                dictation.cancel()
                speech.stop()
                showCamera = true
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
                dictation.cancel()
                speech.stop()
                conversation = environment.makeConversation()
            }
            Spacer()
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
        .fullScreenCover(item: $conversation) { model in
            ConversationView(model: model)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView()
        }
        .sheet(isPresented: $showRecordings) {
            RecordingsView()
        }
        .dictationFailureAlert(dictation)
    }

    private func entry(title: LocalizedStringKey, systemImage: String, prominent: Bool, id: String,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .frame(width: 52, height: 52)
                    .background(prominent ? (dictation.isActive ? Color.red : Color.accentColor)
                                          : Color(.secondarySystemGroupedBackground),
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
            model.inputText = text
            model.translateNow()
            Task {
                await model.waitForTranslation()
                if environment.preferences.autoSpeak, let result = model.result {
                    speech.speak(result, language: model.target)
                }
            }
        }
    }
}

extension ConversationModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
