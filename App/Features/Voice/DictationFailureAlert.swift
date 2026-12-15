import SwiftUI

/// One alert for every place that listens (translate, conversation, word lookup, recording).
private struct DictationFailureAlert: ViewModifier {
    let dictation: Dictation

    func body(content: Content) -> some View {
        content.alert(title, isPresented: binding) {
            if dictation.failure == .permissionDenied {
                Button("action.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            Button("action.ok", role: .cancel) { dictation.clearFailure() }
        } message: {
            if case .recognizer(let code) = dictation.failure {
                Text("voice.error.code \(code)")
            }
        }
    }

    private var binding: Binding<Bool> {
        Binding(get: { dictation.failure != nil }, set: { if !$0 { dictation.clearFailure() } })
    }

    private var title: LocalizedStringKey {
        switch dictation.failure {
        case .permissionDenied: "voice.error.permission"
        case .unsupported: "voice.error.unsupported"
        case .needsNetwork: "voice.error.network"
        case .noSpeech: "voice.error.noSpeech"
        case .recognizer: "voice.error.recognizer"
        case .audio, .none: "voice.error.audio"
        }
    }
}

extension View {
    func dictationFailureAlert(_ dictation: Dictation) -> some View {
        modifier(DictationFailureAlert(dictation: dictation))
    }
}

/// Visible "listening" feedback: an animated waveform and a prompt to speak.
struct ListeningIndicator: View {
    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, options: .repeating)
                .foregroundStyle(Color.red)
            Text("voice.listening")
                .foregroundStyle(.secondary)
        }
        .font(.title3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("voice.listening")
    }
}
