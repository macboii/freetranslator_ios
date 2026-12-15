import SwiftUI
import SwiftData
import FTCore

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @State private var saveHistory = true
    @State private var confirmReset = false
    @State private var autoSpeak = false
    @State private var speakSlowly = false

    var body: some View {
        NavigationStack {
            @Bindable var environment = environment
            Form {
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
                }
                Section {
                    Toggle("settings.saveHistory", isOn: $saveHistory)
                        .onChange(of: saveHistory) { _, value in environment.preferences.saveHistory = value }
                    Button("settings.resetEngines") { confirmReset = true }
                } footer: {
                    Text("settings.resetEngines.footer")
                }

                Section("settings.about") {
                    LabeledContent("settings.version", value: Self.version)
                    Label("settings.privacy", systemImage: "lock.shield")
                        .foregroundStyle(.secondary)
                        .font(.footnote)
                }
            }
            .navigationTitle("tab.settings")
            .onAppear {
                saveHistory = environment.preferences.saveHistory
                autoSpeak = environment.preferences.autoSpeak
                speakSlowly = environment.preferences.speakSlowly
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

/// Vocabulary arrives in Phase 5; until then the tab explains what it will hold.
struct VocabularyView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("vocabulary.empty.title", systemImage: "text.book.closed",
                                   description: Text("vocabulary.empty.detail"))
                .navigationTitle("tab.vocabulary")
        }
    }
}

#Preview {
    let environment = AppEnvironment(isUITesting: true)
    SettingsView()
        .environment(environment)
        .modelContainer(environment.modelContainer)
}
