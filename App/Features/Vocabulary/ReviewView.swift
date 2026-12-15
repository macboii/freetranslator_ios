import SwiftUI
import FTCore

/// Flash-card review: front shows the saved term, tap to flip, then "know" / "don't know" (F7).
struct ReviewView: View {
    let items: [VocabItem]
    @Environment(AppEnvironment.self) private var environment
    @Environment(SpeechSynthesizer.self) private var speech
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var queue: [VocabItem] = []
    @State private var index = 0
    @State private var flipped = false
    @State private var known = 0
    @State private var missed: [VocabItem] = []
    @State private var drag: CGFloat = 0

    var body: some View {
        NavigationStack {
            Group {
                if index < queue.count {
                    card(queue[index])
                } else {
                    summary
                }
            }
            .padding(Spacing.l)
            .background(Color(.systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("action.close") { dismiss() }
                }
                if index < queue.count {
                    ToolbarItem(placement: .principal) {
                        Text(verbatim: "\(index + 1) / \(queue.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .onAppear { if queue.isEmpty { queue = items } }
    }

    private func card(_ item: VocabItem) -> some View {
        VStack(spacing: Spacing.l) {
            ProgressView(value: Double(index), total: Double(max(queue.count, 1)))
            Spacer()
            VStack(spacing: Spacing.m) {
                Text(Language(item.sourceLanguage).displayName)
                    .font(.footnote).foregroundStyle(.secondary)
                Text(item.term)
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .environment(\.layoutDirection, Language(item.sourceLanguage).layoutDirection)
                if flipped {
                    Divider().frame(width: 48)
                    Text(Language(item.targetLanguage).displayName)
                        .font(.footnote).foregroundStyle(.secondary)
                    Text(item.meaning)
                        .font(.title2)
                        .multilineTextAlignment(.center)
                        .environment(\.layoutDirection, Language(item.targetLanguage).layoutDirection)
                    if speech.canSpeak(Language(item.targetLanguage)) {
                        IconButton(systemImage: "speaker.wave.2.fill", label: "action.speak") {
                            speech.speak(item.meaning, language: Language(item.targetLanguage))
                        }
                    }
                } else {
                    Text("review.tapToFlip").font(.subheadline).foregroundStyle(.tertiary)
                }
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity, minHeight: 300)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .offset(x: drag)
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag) / 25))
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(reduceMotion ? nil : .snappy) { flipped.toggle() } }
            .gesture(DragGesture()
                .onChanged { drag = $0.translation.width }
                .onEnded { value in
                    if abs(value.translation.width) > 110 {
                        answer(item, knewIt: value.translation.width > 0)
                    } else {
                        withAnimation(.snappy) { drag = 0 }
                    }
                })
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("review.tapToFlip"))
            Spacer()
            HStack(spacing: Spacing.s) {
                answerButton("review.dontKnow", prominent: false) { answer(item, knewIt: false) }
                answerButton("review.know", prominent: true) { answer(item, knewIt: true) }
            }
            Text("review.swipeHint").font(.footnote).foregroundStyle(.secondary)
        }
        .sensoryFeedback(.selection, trigger: index)
    }

    private var summary: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: "checkmark.seal.fill").font(.system(size: 64)).foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("review.done.title").font(.title.bold())
            Text("review.done.score \(known) \(missed.count)")
                .font(.title3).foregroundStyle(.secondary)
            if !missed.isEmpty {
                answerButton("review.retryMissed", prominent: true) {
                    queue = missed
                    missed = []
                    known = 0
                    index = 0
                    flipped = false
                }
            }
            answerButton("action.done", prominent: missed.isEmpty) { dismiss() }
            Spacer()
            HouseAdCard(placement: .reviewSummary)
        }
    }

    private func answerButton(_ title: LocalizedStringKey, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.bordered)
        .tint(prominent ? .accentColor : .secondary)
        .buttonBorderShape(.roundedRectangle(radius: Radius.control))
    }

    private func answer(_ item: VocabItem, knewIt: Bool) {
        environment.vocabulary.record(item, knewIt: knewIt)
        if knewIt { known += 1 } else { missed.append(item) }
        withAnimation(.snappy) {
            drag = 0
            flipped = false
            index += 1
        }
    }
}
