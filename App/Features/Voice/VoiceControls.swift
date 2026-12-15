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
            entry(title: "conversation.title", systemImage: "bubble.left.and.bubble.right.fill",
                  prominent: false, id: "entry.conversation") {
                dictation.cancel()
                speech.stop()
                conversation = environment.makeConversation()
            }
            Spacer()
        }
        .padding(.top, Spacing.xs)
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
        .alert(failureTitle, isPresented: failureBinding) {
            if dictation.failure == .permissionDenied {
                Button("action.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            Button("action.ok", role: .cancel) { dictation.clearFailure() }
        }
    }

    private func entry(title: LocalizedStringKey, systemImage: String, prominent: Bool, id: String,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .frame(width: 64, height: 64)
                    .background(prominent ? (dictation.isActive ? Color.red : Color.accentColor)
                                          : Color(.secondarySystemGroupedBackground),
                                in: Circle())
                    .foregroundStyle(prominent ? Color.white : Color.accentColor)
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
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

    private var failureBinding: Binding<Bool> {
        Binding(get: { dictation.failure != nil }, set: { if !$0 { dictation.clearFailure() } })
    }

    private var failureTitle: LocalizedStringKey {
        switch dictation.failure {
        case .permissionDenied: "voice.error.permission"
        case .unsupported: "voice.error.unsupported"
        case .needsNetwork: "voice.error.network"
        case .audio, .none: "voice.error.audio"
        }
    }
}

extension ConversationModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
