import SwiftUI

@main
struct ZeroTranslatorApp: App {
    @State private var environment = AppEnvironment.live()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(environment)
                .environment(environment.translate)
                .environment(environment.speech)
                .appleTranslationHost(environment.appleBridge)
                .preferredColorScheme(environment.colorScheme)
                .task(priority: .utility) { await environment.warmUp() }
        }
        .modelContainer(environment.modelContainer)
    }
}

struct RootView: View {
    enum TabID: Hashable { case translate, history, vocabulary, settings }
    @Environment(AppEnvironment.self) private var environment
    @State private var selection: TabID = .translate
    @State private var showOnboarding = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("tab.translate", systemImage: "character.bubble", value: TabID.translate) {
                TranslateView()
            }
            Tab("tab.history", systemImage: "clock", value: TabID.history) {
                HistoryView(onOpen: { selection = .translate })
            }
            Tab("tab.vocabulary", systemImage: "text.book.closed", value: TabID.vocabulary) {
                VocabularyView()
            }
            Tab("tab.settings", systemImage: "gearshape", value: TabID.settings) {
                SettingsView()
            }
        }
        .onAppear { showOnboarding = !environment.preferences.onboardingDone }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView { showOnboarding = false }
        }
    }
}
