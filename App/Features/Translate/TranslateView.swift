import SwiftUI
import SwiftData
import TipKit
import FTCore

struct TranslateView: View {
    @Environment(TranslateModel.self) private var model
    @Environment(SpeechSynthesizer.self) private var speech
    @Environment(AppEnvironment.self) private var environment
    @FocusState private var inputFocused: Bool
    @State private var picker: LanguagePickerView.Side?
    /// Frame of the input card, so a tap there never puts the keyboard away.
    @State private var inputFrame: CGRect = .zero
    private static let space = "translate.scroll"
    @State private var expandedText: ExpandedText?
    @State private var launchSeconds: Double?
    /// The entry bar slides away while scrolling down so it never covers the word chips at the
    /// bottom, and comes back on any scroll up (the safe-area space stays, so nothing jumps).
    @State private var barTucked = false
    /// The weekly app recommendation, while it is on screen (`HomePromo`).
    @State private var promo: HouseAd?
    @State private var online = OnlineStatus()

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    LanguageBar(model: model, picker: $picker)
                    InputCard(text: $model.inputText, focused: $inputFocused, picker: $picker,
                              isListening: environment.dictation.isActive && model.inputText.isEmpty,
                              detected: model.isAutoDetect ? model.detected : nil,
                              language: model.effectiveSource,
                              onClear: { model.clear() },
                              onDone: {
                                  inputFocused = false
                                  model.translateNow()
                              })
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.space)) } action: { inputFrame = $0 }
                    // Inline, never a popover: a popover over a button swallows the first tap.
                    if !inputFocused, let tip = HomeTips.group.currentTip as? VoiceTip {
                        TipView(tip)
                    }
                    if inputFocused {
                        TipView(KeyboardTip())
                    }
                    ResultSection(expandedText: $expandedText)
                    if model.phase == .done, let source = model.effectiveSource, !inputFocused {
                        SourceWordsStrip(text: model.inputText, source: source, target: model.target)
                    }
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
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
                if new < 24 {
                    barTucked = false
                } else if new - old > 6 {
                    barTucked = true
                } else if old - new > 6 {
                    barTucked = false
                }
            }
            // Tapping outside the input (empty space, result text) puts the keyboard away.
            // Simultaneous, so text selection and the Copy menu keep working; taps inside the input are ignored.
            .simultaneousGesture(SpatialTapGesture(coordinateSpace: .named(Self.space)).onEnded { tap in
                if !inputFrame.contains(tap.location) { inputFocused = false }
            })
            .coordinateSpace(.named(Self.space))
            // Entry buttons stay pinned above the tab bar so long results never push them away.
            // While typing they step aside for the keyboard.
            .safeAreaInset(edge: .bottom) {
                if !inputFocused {
                    VStack(spacing: Spacing.xs) {
                        if let promo, promoAllowed {
                            HomePromoBanner(ad: promo) {
                                HomePromo.close()
                                withAnimation(.snappy) { self.promo = nil }
                            }
                            .padding(.horizontal, Spacing.m)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        EntryButtons(onTranslate: { inputFocused = true })
                    }
                    .padding(.vertical, Spacing.xs)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                    .offset(y: barTucked ? 160 : 0)
                    .opacity(barTucked ? 0 : 1)
                    .animation(.snappy, value: barTucked)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: inputFocused)
            .animation(.snappy, value: promo)
            .onChange(of: model.phase) { _, phase in
                if phase == .done { HomePromo.recordTranslation() }
            }
            // On the idle home screen only, once it has settled: never over typing, listening or a result.
            .task(id: promoAllowed) {
                // `-show-promo` (debug builds) shows it at once to check the layout.
                #if DEBUG
                let forced = ProcessInfo.processInfo.arguments.contains("-show-promo")
                #else
                let forced = false
                #endif
                guard promoAllowed, promo == nil, HomePromo.isDue() || forced, let ad = HouseAds.all.first else { return }
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, promoAllowed else { return }
                HomePromo.markShown()
                promo = ad
                try? await Task.sleep(for: .seconds(HomePromo.visibleSeconds))
                promo = nil
            }
            .onChange(of: promoAllowed) { _, allowed in if !allowed { promo = nil } }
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

extension TranslateView {
    /// The recommendation appears only on the idle, online home screen, outside tests and screenshots.
    private var promoAllowed: Bool {
        environment.preferences.onboardingDone && online.isOnline && model.inputText.isEmpty && !inputFocused && !environment.dictation.isActive
            && !barTucked && !environment.isUITesting && !environment.isDemo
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
    @Binding var picker: LanguagePickerView.Side?
    let isListening: Bool
    let detected: Language?
    let language: Language?
    let onClear: () -> Void
    let onDone: () -> Void
    @State private var copied = 0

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
            HStack(spacing: Spacing.s) {
                Spacer()
                if focused.wrappedValue {
                    Button {
                        KeyboardTip().invalidate(reason: .actionPerformed)
                        onDone()
                    } label: {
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
                    Button {
                        UIPasteboard.general.string = text
                        copied += 1
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .sensoryFeedback(.success, trigger: copied)
                    .accessibilityLabel(Text("action.copy"))
                    .accessibilityIdentifier("input.copy")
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
                // No Paste button (user decision 2026-12-15): long-press the input for the system Paste menu.
                MicButton(picker: $picker)
            }
        }
        .card()
        .contentShape(Rectangle())
        // A plain onTapGesture here swallowed taps on selected text, so the Copy menu never showed.
        .simultaneousGesture(TapGesture().onEnded { if !focused.wrappedValue { focused.wrappedValue = true } })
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
