import SwiftUI
import SwiftData
import FTCore

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @State private var saveHistory = true
    @State private var confirmReset = false
    @State private var confirmDeleteHistory = false
    @State private var tipsResetPending = false
    @State private var autoSpeak = false
    @State private var speakSlowly = false

    var body: some View {
        NavigationStack {
            @Bindable var environment = environment
            Form {
                // Permissions, speech models and Apple Intelligence: problems first, fixable in place.
                ReadinessSection()
                Section("settings.languages") {
                    NavigationLink("languages.manage.title") { LanguageManagementView() }
                }
                Section("settings.display") {
                    Picker("settings.appearance", selection: $environment.appearance) {
                        Text("settings.appearance.dark").tag(Preferences.Appearance.dark)
                        Text("settings.appearance.light").tag(Preferences.Appearance.light)
                        Text("settings.appearance.system").tag(Preferences.Appearance.system)
                    }
                    .accessibilityIdentifier("settings.appearance")
                }
                Section("settings.speech") {
                    Toggle("settings.autoSpeak", isOn: $autoSpeak)
                        .onChange(of: autoSpeak) { _, value in environment.preferences.autoSpeak = value }
                    Toggle("settings.speakSlowly", isOn: $speakSlowly)
                        .onChange(of: speakSlowly) { _, value in
                            environment.updateSpeechSettings(slow: value, voices: environment.preferences.voices)
                        }
                    NavigationLink("settings.voices") { VoiceSettingsView() }
                    if TranscriptCorrector.isAvailable {
                        Toggle("settings.recordingAICorrection", isOn: Binding(
                            get: { environment.preferences.recordingAICorrection },
                            set: { environment.preferences.recordingAICorrection = $0 }))
                    }
                }
                Section {
                    Toggle("settings.saveHistory", isOn: $saveHistory)
                        .onChange(of: saveHistory) { _, value in environment.preferences.saveHistory = value }
                    Button("settings.deleteHistory", role: .destructive) { confirmDeleteHistory = true }
                    Button("settings.resetEngines") { confirmReset = true }
                } header: {
                    Text("settings.data")
                } footer: {
                    Text("settings.resetEngines.footer")
                }
                Section {
                    Button("settings.tips.reset") {
                        AppTips.showAgainOnNextLaunch()
                        tipsResetPending = true
                    }
                    AppscapeSupportRows()
                } header: {
                    Text("settings.support")
                } footer: {
                    if tipsResetPending { Text("settings.tips.reset.done") }
                }
                // The developer's other apps (F11): always here, never on translating screens.
                MoreAppsSection()
                Section {
                    LabeledContent("settings.version", value: Self.version)
                    Link(destination: AppStoreLinks.privacyURL) {
                        Label("settings.privacyPolicy", systemImage: "hand.raised")
                    }
                    NavigationLink("settings.engines") { EngineNoticeView() }
                } header: {
                    Text("settings.about")
                } footer: {
                    Text("settings.freeNote")
                }
            }
            .navigationDestination(isPresented: $environment.showReadiness) { ReadinessView(model: ReadinessModel()) }
            .navigationTitle("tab.settings")
            .navigationBarTitleDisplayMode(.inline)
            .contentMargins(.top, Spacing.xs, for: .scrollContent)
            .onAppear {
                saveHistory = environment.preferences.saveHistory
                autoSpeak = environment.preferences.autoSpeak
                speakSlowly = environment.preferences.speakSlowly
            }
            .confirmationDialog("settings.deleteHistory", isPresented: $confirmDeleteHistory, titleVisibility: .visible) {
                Button("settings.deleteHistory.confirm", role: .destructive) { environment.history.deleteAll() }
            } message: {
                Text("settings.deleteHistory.message")
            }
            .confirmationDialog("settings.resetEngines", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("settings.resetEngines.confirm", role: .destructive) {
                    environment.preferences.resetPreferredEngines()
                }
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(short) (\(build))"
    }
}

/// Which engines translate, what leaves the device, and Google's required disclaimer.
struct EngineNoticeView: View {
    var body: some View {
        Form {
            Section {
                Text("settings.engines.apple")
            }
            Section {
                Text("settings.engines.mlKit")
                Image("GoogleTranslateBadge")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 16)
                    .accessibilityLabel(Text(verbatim: "powered by Google Translate"))
                // Required verbatim by Google's attribution requirements; intentionally not localized.
                Text(verbatim: "THIS SERVICE MAY CONTAIN TRANSLATIONS POWERED BY GOOGLE. GOOGLE DISCLAIMS ALL WARRANTIES RELATED TO THE TRANSLATIONS, EXPRESS OR IMPLIED, INCLUDING ANY WARRANTIES OF ACCURACY, RELIABILITY, AND ANY IMPLIED WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let url = URL(string: "https://cloud.google.com/translate") {
                    Link("settings.engines.googleLink", destination: url)
                }
            }
        }
        .navigationTitle("settings.engines")
        .navigationBarTitleDisplayMode(.inline)
        .contentMargins(.top, Spacing.xs, for: .scrollContent)
    }
}

/// Voice per language, from the voices installed on this device (F3).
struct VoiceSettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var voices: [String: String] = [:]

    private var languages: [Language] {
        LanguageCatalog.planned.languages
            .filter { !environment.speech.voices(for: $0).isEmpty }
            .sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                ForEach(languages) { language in
                    Picker(language.displayName, selection: binding(for: language)) {
                        Text("settings.voices.automatic").tag(String?.none)
                        ForEach(environment.speech.voices(for: language)) { voice in
                            Text(verbatim: voice.name + (voice.isEnhanced ? " ★" : "")).tag(Optional(voice.id))
                        }
                    }
                }
            } footer: {
                Text("settings.voices.footer")
            }
        }
        .navigationTitle("settings.voices")
        .navigationBarTitleDisplayMode(.inline)
        .contentMargins(.top, Spacing.xs, for: .scrollContent)
        .onAppear { voices = environment.preferences.voices }
    }

    private func binding(for language: Language) -> Binding<String?> {
        Binding {
            voices[language.code]
        } set: { id in
            voices[language.code] = id
            environment.updateSpeechSettings(slow: environment.preferences.speakSlowly, voices: voices)
            if let id, let voice = environment.speech.voices(for: language).first(where: { $0.id == id }) {
                _ = voice
                environment.speech.speak(PartnerPrompt.text(for: language), language: language)
            }
        }
    }
}

#Preview {
    let environment = AppEnvironment(isUITesting: true)
    SettingsView()
        .environment(environment)
        .modelContainer(environment.modelContainer)
}
