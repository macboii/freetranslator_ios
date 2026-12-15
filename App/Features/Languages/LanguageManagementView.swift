import SwiftUI
import FTCore

/// Settings > Languages: what is downloaded, how much space it takes, and deleting (F9).
/// Apple languages are managed by iOS, so they are listed with a pointer to the Settings app.
struct LanguageManagementView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var mlKitLanguages: [Language] = []
    @State private var appleInstalled: [Language] = []
    @State private var deleting: Language?

    private var mlKit: MLKitTranslationEngine? {
        environment.registry.engine(.mlKit) as? MLKitTranslationEngine
    }

    var body: some View {
        List {
            Section {
                LabeledContent("languages.manage.storage") {
                    Text(verbatim: storageText)
                }
            }
            Section {
                if mlKitLanguages.isEmpty {
                    Text("languages.manage.mlKit.empty").foregroundStyle(.secondary)
                }
                ForEach(mlKitLanguages) { language in
                    LabeledContent(language.displayName) {
                        Text(verbatim: "≈\(MLKitTranslationEngine.approximateModelMegabytes)MB")
                    }
                    .swipeActions {
                        Button("action.delete", role: .destructive) { deleting = language }
                    }
                }
            } header: {
                Text("languages.manage.mlKit")
            } footer: {
                Text("languages.manage.mlKit.footer")
            }
            Section {
                if appleInstalled.isEmpty {
                    Text("languages.manage.apple.empty").foregroundStyle(.secondary)
                } else {
                    Text(verbatim: appleInstalled.map(\.displayName).joined(separator: " · "))
                }
                Button("action.openSettings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            } header: {
                Text("languages.manage.apple")
            } footer: {
                Text("languages.manage.apple.footer")
            }
        }
        .navigationTitle("languages.manage.title")
        .navigationBarTitleDisplayMode(.inline)
        .contentMargins(.top, Spacing.xs, for: .scrollContent)
        .task { await reload() }
        .confirmationDialog("languages.manage.delete.confirm", isPresented: deletingBinding, titleVisibility: .visible,
                            presenting: deleting) { language in
            Button("action.delete", role: .destructive) {
                Task {
                    try? await mlKit?.delete(language)
                    environment.readiness.invalidate()
                    await reload()
                }
            }
        }
    }

    private var storageText: String {
        let megabytes = mlKitLanguages.count * MLKitTranslationEngine.approximateModelMegabytes
        return String(localized: "languages.manage.storage.value \(mlKitLanguages.count) \(megabytes)")
    }

    private var deletingBinding: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func reload() async {
        mlKitLanguages = mlKit?.downloadedLanguages() ?? []
        await environment.readiness.load(side: .target, anchor: .korean)
        let ready = environment.readiness.readiness(side: .target, anchor: .korean) ?? [:]
        let appleCodes = Set(LanguageCatalog.planned.entries.filter(\.plannedApple).map(\.language))
        appleInstalled = ([.korean] + ready.filter { $0.value == .ready && appleCodes.contains($0.key) }.map(\.key))
            .sorted { $0.displayName.localizedCompare($1.displayName) == .orderedAscending }
    }
}
