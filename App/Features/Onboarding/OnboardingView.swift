import SwiftUI
import FTCore

/// First launch: the promise, the two languages to prepare offline, done. Skippable at every step.
struct OnboardingView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var model
    @State private var page = 0
    @State private var first: Language = .korean
    @State private var second: Language = .english
    @State private var preparing = false
    @State private var prepared = false
    @State private var picker: Slot?
    let onFinish: () -> Void

    enum Slot: Identifiable { case first, second; var id: Self { self } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("onboarding.skip") { finish() }
                    .padding(Spacing.m)
                    .accessibilityIdentifier("onboarding.skip")
            }
            TabView(selection: $page) {
                promise.tag(0)
                languages.tag(1)
                ready.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
        }
        .background(Color(.systemGroupedBackground))
        .onAppear(perform: chooseDefaults)
        .sheet(item: $picker) { slot in
            OnboardingLanguageList(selected: slot == .first ? first : second) { language in
                if slot == .first { first = language } else { second = language }
                if first == second { second = first == .korean ? .english : .korean }
                prepared = false
            }
        }
    }

    private var promise: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: "character.bubble.fill")
                .font(.system(size: 72))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("onboarding.promise.title")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("onboarding.promise.detail")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            primaryButton("onboarding.next") { withAnimation { page = 1 } }
        }
        .padding(Spacing.l)
        .padding(.bottom, Spacing.xl)
    }

    private var languages: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Text("onboarding.languages.title")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text("onboarding.languages.detail")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(spacing: Spacing.s) {
                languageRow(first) { picker = .first }
                languageRow(second) { picker = .second }
            }
            Spacer()
            if preparing {
                ProgressView("onboarding.languages.preparing")
            } else {
                primaryButton(prepared ? "onboarding.next" : "onboarding.languages.download") {
                    if prepared { withAnimation { page = 2 } } else { prepareLanguages() }
                }
                Button("onboarding.later") { withAnimation { page = 2 } }
                    .frame(minHeight: 44)
            }
        }
        .padding(Spacing.l)
        .padding(.bottom, Spacing.xl)
    }

    private var ready: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("onboarding.ready.title")
                .font(.largeTitle.bold())
            Text(prepared ? "onboarding.ready.offline" : "onboarding.ready.later")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
            primaryButton("onboarding.start") { finish() }
                .accessibilityIdentifier("onboarding.start")
        }
        .padding(Spacing.l)
        .padding(.bottom, Spacing.xl)
    }

    private func languageRow(_ language: Language, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(language.displayName).font(.headline)
                Spacer()
                if prepared {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: 52)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func primaryButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: Radius.control))
    }

    /// Korean devices start with Korean + English; visitors start with their language + Korean.
    private func chooseDefaults() {
        let device = Locale.current.language.languageCode?.identifier
        let match = LanguageCatalog.planned.languages.first { $0.code == device || $0.code.hasPrefix((device ?? "") + "-") }
        if let match, match != .korean {
            first = match
            second = .korean
        } else {
            first = .korean
            second = .english
        }
    }

    private func prepareLanguages() {
        preparing = true
        Task {
            let pair = LanguagePair(source: first, target: second)
            let statuses = await environment.registry.statuses(for: pair)
            let plan = EngineRouter().route(pair, statuses: statuses)
            if plan.primary == nil, let engine = plan.downloadable.first {
                try? await environment.registry.engine(engine)?.prepare(pair)
                environment.readiness.invalidate()
            }
            let after = EngineRouter().route(pair, statuses: await environment.registry.statuses(for: pair))
            prepared = after.primary != nil
            preparing = false
            if prepared { withAnimation { page = 2 } }
        }
    }

    private func finish() {
        // The chosen languages are only downloaded here. Source stays on auto detect and the target stays
        // the user's own language (docs/01 §1); picking a target on the home screen is what changes it.
        model.setSource(nil)
        environment.preferences.onboardingDone = true
        onFinish()
    }
}

private struct OnboardingLanguageList: View {
    let selected: Language
    let onSelect: (Language) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(filtered) { language in
                Button {
                    onSelect(language)
                    dismiss()
                } label: {
                    HStack {
                        Text(language.displayName)
                        Spacer()
                        if language == selected {
                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text("languages.search"))
            .navigationTitle("onboarding.languages.title")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var filtered: [Language] {
        let all = LanguageCatalog.planned.languages
            .sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
        return query.isEmpty ? all : all.filter { $0.displayName.localizedCaseInsensitiveContains(query) }
    }
}
