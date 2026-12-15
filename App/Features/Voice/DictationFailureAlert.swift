import SwiftUI

/// One alert for every place that listens (translate, conversation, word lookup, recording):
/// the cause, what to do, and a way to Settings > "Ready on this iPhone" (F3 failure guidance).
private struct DictationFailureAlert: ViewModifier {
    let dictation: Dictation
    let onRetry: (() -> Void)?
    @Environment(AppEnvironment.self) private var environment

    func body(content: Content) -> some View {
        content.alert(title, isPresented: binding, presenting: dictation.failure) { failure in
            buttons(for: failure)
            Button("readiness.open") {
                dictation.clearFailure()
                environment.showReadiness = true
            }
            Button("action.close", role: .cancel) { dictation.clearFailure() }
        } message: { failure in
            message(for: failure)
        }
    }

    @ViewBuilder
    private func buttons(for failure: Dictation.Failure) -> some View {
        let repeated = dictation.failureStreak >= 2 && environment.canChooseRecognizer
        switch failure {
        case .permissionDenied:
            Button("action.openSettings") {
                dictation.clearFailure()
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        case .needsNetwork:
            Button("voice.download") {
                dictation.clearFailure()
                Task { if await dictation.downloadModel() { onRetry?() } }
            }
        case .unsupported:
            Button("voice.useKeyboard") { dictation.clearFailure() }
        case .noSpeech, .recognizer:
            // The same failure twice: changing the recognizer is the likelier fix, so it comes first.
            if repeated { switchButton }
            if let onRetry {
                Button(failure == .noSpeech ? "voice.speakAgain" : "voice.retry") {
                    dictation.clearFailure()
                    onRetry()
                }
            }
            if !repeated, environment.canChooseRecognizer { switchButton }
        case .audio:
            if let onRetry {
                Button("voice.retry") {
                    dictation.clearFailure()
                    onRetry()
                }
            }
        }
    }

    private var switchButton: some View {
        Button("voice.switchRecognizer") {
            dictation.clearFailure()
            environment.switchRecognizer()
            onRetry?()
        }
    }

    @ViewBuilder
    private func message(for failure: Dictation.Failure) -> some View {
        switch failure {
        case .permissionDenied: Text("voice.error.permission.detail")
        case .needsNetwork: Text("voice.error.network.detail")
        case .unsupported: Text("voice.error.unsupported.detail")
        case .noSpeech: Text("voice.error.noSpeech.detail")
        case .audio: Text("voice.error.audio.detail")
        case .recognizer(let code): Text("voice.error.code \(code)")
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
    /// `onRetry` starts listening again; without it the alert offers no retry button.
    func dictationFailureAlert(_ dictation: Dictation, onRetry: (() -> Void)? = nil) -> some View {
        modifier(DictationFailureAlert(dictation: dictation, onRetry: onRetry))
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

/// The mic button: a mic while idle; while listening, a red "Stop" with the elapsed time, since a
/// manual session only ends when the user taps it.
struct MicStopButton: View {
    let dictation: Dictation
    var idleSize: CGFloat = 44
    var idleTint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if dictation.isActive {
                HStack(spacing: Spacing.xxs) {
                    Image(systemName: "stop.fill")
                    Text("voice.stop")
                    if let since = dictation.listeningSince {
                        TimelineView(.periodic(from: since, by: 1)) { context in
                            Text(verbatim: Self.elapsed(from: since, to: context.date))
                                .monospacedDigit()
                        }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: idleSize)
                .background(Color.red, in: Capsule())
                .foregroundStyle(.white)
            } else {
                Image(systemName: "mic.fill")
                    .font(.title3)
                    .frame(width: idleSize, height: idleSize)
                    .background(idleTint, in: Circle())
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: dictation.isActive)
        .accessibilityLabel(Text(dictation.isActive ? "voice.stop" : "voice.title"))
        .animation(.snappy, value: dictation.isActive)
    }

    static func elapsed(from start: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

