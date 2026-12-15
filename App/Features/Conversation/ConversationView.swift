import SwiftUI
import TipKit
import FTCore

struct ConversationView: View {
    @State var model: ConversationModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEnd = false

    var body: some View {
        VStack(spacing: 0) {
            ConversationHalf(model: model, side: .partner)
                .rotationEffect(model.layout == .faceToFace ? .degrees(180) : .zero)
            controlBar
            TipView(ConversationTip())
                .padding(.bottom, Spacing.xs)
            ConversationHalf(model: model, side: .me)
        }
        .padding(.horizontal, Spacing.s)
        .background(Color(.systemGroupedBackground))
        .task { await model.loadSpeechSupport() }
        .dictationFailureAlert(model.dictation)
        .onDisappear { model.end(saving: false) }
        .animation(.default, value: model.layout)
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .confirmationDialog("conversation.save.title", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("conversation.save") {
                model.end(saving: true)
                dismiss()
            }
            Button("conversation.discard", role: .destructive) {
                model.end(saving: false)
                dismiss()
            }
        }
    }

    private var controlBar: some View {
        HStack(spacing: Spacing.xs) {
            IconButton(systemImage: "xmark", label: "action.close", tint: .primary) {
                if model.hasContent {
                    confirmEnd = true
                } else {
                    model.end(saving: false)
                    dismiss()
                }
            }
            .accessibilityIdentifier("conversation.close")
            Spacer()
            if model.dictation.isActive {
                Label("conversation.onDevice", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            IconButton(systemImage: model.autoSpeak ? "speaker.wave.2.fill" : "speaker.slash",
                       label: "conversation.autoSpeak", tint: .primary) {
                model.autoSpeak.toggle()
            }
            .accessibilityIdentifier("conversation.autoSpeak")
            IconButton(systemImage: "arrow.left.arrow.right", label: "action.swap", tint: .primary) {
                model.swapLanguages()
            }
            IconButton(systemImage: model.layout == .faceToFace ? "rectangle.split.1x2" : "arrow.up.arrow.down",
                       label: model.layout == .faceToFace ? "conversation.layout.sideBySide" : "conversation.layout.faceToFace",
                       tint: .primary) {
                model.layout = model.layout == .faceToFace ? .sideBySide : .faceToFace
            }
            .accessibilityIdentifier("conversation.layout")
        }
        .frame(height: 52)
    }
}

/// One person's half: their latest line in their language and their microphone.
private struct ConversationHalf: View {
    let model: ConversationModel
    let side: ConversationModel.Side
    @State private var typed = ""

    private var language: Language { model.language(of: side) }
    private var isActive: Bool { model.activeSide == side && model.dictation.isActive }
    private var isPartner: Bool { side == .partner }

    var body: some View {
        VStack(spacing: Spacing.m) {
            Spacer(minLength: 0)
            Group {
                if let live = model.liveText(for: side) {
                    Text(live.isEmpty ? listeningLabel : live)
                        .foregroundStyle(.secondary)
                } else if let latest = model.latestText(for: side) {
                    VStack(spacing: Spacing.xs) {
                        Text(latest)
                            .accessibilityIdentifier("conversation.text.\(isPartner ? "partner" : "me")")
                        if model.showsGoogleAttribution(for: side) {
                            Image("GoogleTranslateBadge")
                                .resizable()
                                .scaledToFit()
                                .frame(height: 14)
                                .accessibilityLabel(Text(verbatim: "powered by Google Translate"))
                        }
                    }
                } else {
                    Text(prompt)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.title.weight(.semibold))
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            .environment(\.layoutDirection, language.layoutDirection)
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            if model.canSpeak(side) {
                micButton
            } else {
                typeField
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isActive ? Color.accentColor.opacity(0.18) : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var micButton: some View {
        Button {
            model.toggleListening(side)
        } label: {
            Label {
                Text(isActive ? String(localized: "conversation.stop") : micTitle)
            } icon: {
                Image(systemName: isActive ? "stop.fill" : "mic.fill")
            }
            .font(.headline)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: 56)
            .background(isActive ? Color.red : Color.accentColor, in: Capsule())
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .light), trigger: isActive)
        .accessibilityIdentifier("conversation.mic.\(isPartner ? "partner" : "me")")
    }

    private var typeField: some View {
        HStack {
            TextField(text: $typed) { Text(verbatim: PartnerPrompt.autonym(language)) }
                .textFieldStyle(.roundedBorder)
                .submitLabel(.send)
                .onSubmit {
                    model.submit(typed, from: side)
                    typed = ""
                }
        }
    }

    /// The partner sees their own language; I see mine.
    private var micTitle: String {
        isPartner ? PartnerPrompt.autonym(language) : language.displayName
    }

    private var prompt: String {
        isPartner ? PartnerPrompt.text(for: language) : String(localized: "conversation.prompt.me")
    }

    private var listeningLabel: String {
        isPartner ? "…" : String(localized: "conversation.listening")
    }
}
