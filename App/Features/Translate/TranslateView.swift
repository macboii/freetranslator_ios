import SwiftUI
import SwiftData
import FTCore

struct TranslateView: View {
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Environment(AppEnvironment.self) private var environment
    @FocusState private var inputFocused: Bool
    @State private var picker: LanguagePickerView.Side?
    @State private var expandedText: ExpandedText?
    @State private var launchSeconds: Double?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    LanguageBar(model: model, picker: $picker)
                    InputCard(text: $model.inputText, focused: $inputFocused,
                              isListening: environment.dictation.isActive && model.inputText.isEmpty,
                              detected: model.isAutoDetect ? model.detected : nil,
                              language: model.effectiveSource,
                              onClear: { model.clear() },
                              onDone: {
                                  inputFocused = false
                                  model.translateNow()
                              })
                    ResultSection(expandedText: $expandedText)
                    if model.inputText.isEmpty {
                        RecentTranslations()
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.top, Spacing.xs)
                .padding(.bottom, Spacing.xl)
                .animation(.default, value: model.phase)
                .animation(.default, value: model.isComparisonOpen)
            }
            .scrollDismissesKeyboard(.interactively)
            // Entry buttons stay pinned above the tab bar so long results never push them away.
            // While typing they step aside for the keyboard.
            .safeAreaInset(edge: .bottom) {
                if !inputFocused {
                    EntryButtons(picker: $picker)
                        .padding(.vertical, Spacing.xs)
                        .frame(maxWidth: .infinity)
                        .background(.bar)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: inputFocused)
            .onAppear {
                LaunchMetrics.markFirstScreen()
                LaunchMetrics.trace("firstScreen")
                launchSeconds = LaunchMetrics.firstScreenSeconds
            }
            .overlay(alignment: .topLeading) {
                if environment.isUITesting, let launchSeconds {
                    Text(verbatim: String(format: "%.3f", launchSeconds))
                        .font(.caption2)
                        .foregroundStyle(.clear)
                        .accessibilityIdentifier("metrics.launch")
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("tab.translate")
            // Inline title keeps the input close to the top; a large title wastes a full row on the home screen.
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $picker) { side in
                LanguagePickerView(side: side)
            }
            .fullScreenCover(item: $expandedText) { item in
                ExpandedTextView(item: item)
            }
        }
    }
}

struct ExpandedText: Identifiable {
    let text: String
    let language: Language
    var id: String { text }
}

/// Source and target chips with a swap button in between.
private struct LanguageBar: View {
    let model: TranslateModel
    @Binding var picker: LanguagePickerView.Side?

    var body: some View {
        HStack(spacing: Spacing.xs) {
            chip(title: sourceTitle, id: "chip.source") { picker = .source }
            Button {
                model.swap()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("action.swap"))
            .accessibilityIdentifier("swap")
            .sensoryFeedback(.selection, trigger: model.target)
            chip(title: model.target.displayName, id: "chip.target") { picker = .target }
        }
    }

    private var sourceTitle: String {
        if model.isAutoDetect {
            if let detected = model.detected {
                return String(localized: "language.detected \(detected.displayName)")
            }
            return String(localized: "language.auto")
        }
        return model.effectiveSource?.displayName ?? String(localized: "language.auto")
    }

    private func chip(title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xxs) {
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .font(.headline)
            .padding(.horizontal, Spacing.s)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

private struct InputCard: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let isListening: Bool
    let detected: Language?
    let language: Language?
    let onClear: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            TextField("translate.input.placeholder", text: $text, axis: .vertical)
                .font(.title3)
                .lineLimit(3...12)
                .overlay(alignment: .topLeading) {
                    // Covers the placeholder until the first words arrive.
                    if isListening {
                        ListeningIndicator()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground))
                    }
                }
                .focused(focused)
                .environment(\.layoutDirection, language?.layoutDirection ?? .leftToRight)
                .accessibilityIdentifier("input")
            HStack {
                if text.isEmpty {
                    Button {
                        if let pasted = UIPasteboard.general.string { text = pasted }
                    } label: {
                        Label("action.paste", systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, Spacing.s)
                            .frame(minHeight: 36)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("paste")
                }
                Spacer()
                if focused.wrappedValue {
                    Button(action: onDone) {
                        Text("action.done")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, Spacing.m)
                            .frame(minHeight: 36)
                            .background(Color.accentColor, in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("keyboard.done")
                }
                if !text.isEmpty {
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("action.clear"))
                    .accessibilityIdentifier("clear")
                }
            }
        }
        .card()
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
    }
}

#Preview("Translate") {
    let environment = AppEnvironment(isUITesting: true)
    TranslateView()
        .environment(environment)
        .environment(environment.translate)
        .environment(environment.speech)
        .modelContainer(environment.modelContainer)
        .task { environment.translate.inputText = "가까운 지하철역이 어디인가요?" }
}

#Preview("Translate · Dark · XXL") {
    let environment = AppEnvironment(isUITesting: true)
    TranslateView()
        .environment(environment)
        .environment(environment.translate)
        .environment(environment.speech)
        .modelContainer(environment.modelContainer)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
        .task { environment.translate.inputText = "가까운 지하철역이 어디인가요?" }
}
