import SwiftUI
import AVFoundation
import Speech
import FTCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// "Ready on this iPhone": permissions, on-device speech models, Apple Intelligence and the
/// translation/voice settings in one place, problems first. Only public APIs: permissions are asked
/// in place or opened in iOS Settings for this app (`openSettingsURLString`); never `App-prefs:`.
@MainActor
@Observable
final class ReadinessModel {
    enum Permission: Equatable { case granted, denied, notAsked }
    enum Status: Equatable { case ready, problem, info }

    struct Item: Identifiable {
        enum Action { case ask, openSettings, download(Language), none }
        let id: String
        let title: LocalizedStringKey
        let systemImage: String
        let value: LocalizedStringKey
        let detail: LocalizedStringKey?
        let status: Status
        let action: Action
    }

    private(set) var items: [Item] = []
    private(set) var downloading: Language?

    var problems: [Item] { items.filter { $0.status == .problem } }

    func refresh(dictation: Dictation, languages: [Language]) async {
        var result: [Item] = []
        result.append(permissionItem(id: "mic", title: "readiness.mic", image: "mic.fill", state: Self.microphone))
        result.append(permissionItem(id: "speech", title: "readiness.speech", image: "waveform", state: Self.speech))
        result.append(permissionItem(id: "camera", title: "readiness.camera", image: "camera.fill", state: Self.camera))
        for language in languages {
            let availability = await dictation.availability(for: language)
            let status: Status = availability == .ready ? .ready : (availability == .needsDownload ? .problem : .info)
            result.append(Item(
                id: "model.\(language.code)", title: "readiness.speechModel \(language.displayName)",
                systemImage: "waveform.badge.mic",
                value: availability == .ready ? "readiness.ready" : availability == .needsDownload ? "readiness.needsDownload" : "readiness.unsupported",
                detail: availability == .unsupported ? "readiness.speechModel.unsupported" : nil,
                status: status,
                action: availability == .needsDownload ? .download(language) : .none))
        }
        result.append(aiItem())
        // Problems first, then the rest in their usual order.
        items = result.filter { $0.status == .problem } + result.filter { $0.status != .problem }
    }

    func perform(_ action: Item.Action, dictation: Dictation, languages: [Language]) async {
        switch action {
        case .ask:
            _ = await SpeechPermissions.request()
            if Self.camera == .notAsked { _ = await AVCaptureDevice.requestAccess(for: .video) }
        case .openSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
        case .download(let language):
            downloading = language
            _ = await dictation.downloadModel(for: language)
            downloading = nil
        case .none:
            break
        }
        await refresh(dictation: dictation, languages: languages)
    }

    private func permissionItem(id: String, title: LocalizedStringKey, image: String, state: Permission) -> Item {
        Item(id: id, title: title, systemImage: image,
             value: state == .granted ? "readiness.allowed" : state == .denied ? "readiness.denied" : "readiness.notAsked",
             detail: state == .denied ? "readiness.denied.detail" : nil,
             status: state == .granted ? .ready : (state == .denied ? .problem : .info),
             action: state == .denied ? .openSettings : (state == .notAsked ? .ask : .none))
    }

    private func aiItem() -> Item {
        let (value, detail): (LocalizedStringKey, LocalizedStringKey?) = {
            #if canImport(FoundationModels)
            if #available(iOS 26, *) {
                switch SystemLanguageModel.default.availability {
                case .available: return ("readiness.ready", nil)
                case .unavailable(.deviceNotEligible): return ("readiness.ai.notEligible", "readiness.ai.detail")
                case .unavailable(.appleIntelligenceNotEnabled): return ("readiness.ai.off", "readiness.ai.turnOn")
                case .unavailable(.modelNotReady): return ("readiness.ai.preparing", "readiness.ai.detail")
                case .unavailable: return ("readiness.ai.notEligible", "readiness.ai.detail")
                }
            }
            #endif
            return ("readiness.ai.notEligible", "readiness.ai.detail")
        }()
        // Information only: without Apple Intelligence, refine and summaries are simply hidden.
        return Item(id: "ai", title: "readiness.ai", systemImage: "sparkles", value: value, detail: detail,
                    status: FoundationModelsTranslationEngine.isModelAvailable ? .ready : .info, action: .none)
    }

    static var microphone: Permission {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        default: .notAsked
        }
    }

    static var speech: Permission {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .granted
        case .denied, .restricted: .denied
        default: .notAsked
        }
    }

    static var camera: Permission {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .granted
        case .denied, .restricted: .denied
        default: .notAsked
        }
    }
}

/// The section at the top of Settings: problems with a red dot, or "all set", and the full page.
struct ReadinessSection: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate
    @State private var model = ReadinessModel()

    var body: some View {
        Section("settings.device") {
            ForEach(model.problems) { item in
                ReadinessRow(item: item, model: model)
            }
            NavigationLink {
                ReadinessView(model: model)
            } label: {
                HStack {
                    Label("readiness.title", systemImage: model.problems.isEmpty ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(model.problems.isEmpty ? Color.primary : Color.red)
                    Spacer()
                    Text(model.problems.isEmpty ? "readiness.allReady" : "readiness.issues \(model.problems.count)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("settings.readiness")
        }
        .task { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await refresh() }
        }
    }

    private var languages: [Language] { ReadinessView.languages(translate) }

    private func refresh() async {
        await model.refresh(dictation: environment.dictation, languages: languages)
    }
}

struct ReadinessRow: View {
    let item: ReadinessModel.Item
    let model: ReadinessModel
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack {
                if item.status == .problem {
                    Circle().fill(Color.red).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                Label(item.title, systemImage: item.systemImage)
                Spacer()
                Text(item.value).font(.footnote).foregroundStyle(item.status == .problem ? Color.red : Color.secondary)
            }
            if let detail = item.detail {
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            if let label = actionLabel {
                Button {
                    Task {
                        await model.perform(item.action, dictation: environment.dictation,
                                            languages: ReadinessView.languages(translate))
                    }
                } label: {
                    if case .download(let language) = item.action, model.downloading == language {
                        ProgressView()
                    } else {
                        Text(label).font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("readiness.action.\(item.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("readiness.\(item.id)")
    }

    private var actionLabel: LocalizedStringKey? {
        switch item.action {
        case .ask: "readiness.ask"
        case .openSettings: "action.openSettings"
        case .download: "voice.download"
        case .none: nil
        }
    }
}

struct ReadinessView: View {
    let model: ReadinessModel
    @Environment(AppEnvironment.self) private var environment
    @Environment(TranslateModel.self) private var translate

    var body: some View {
        @Bindable var environment = environment
        Form {
            Section {
                ForEach(model.items) { ReadinessRow(item: $0, model: model) }
            } footer: {
                Text("readiness.footer")
            }
            Section("readiness.speechSection") {
                if environment.canChooseRecognizer {
                    Picker("readiness.recognizer", selection: $environment.recognizerChoice) {
                        Text("readiness.recognizer.automatic").tag(FallbackSpeechRecognizer.Choice.automatic)
                        Text(verbatim: "SpeechAnalyzer").tag(FallbackSpeechRecognizer.Choice.analyzer)
                        Text(verbatim: "SFSpeechRecognizer").tag(FallbackSpeechRecognizer.Choice.legacy)
                    }
                    .accessibilityIdentifier("readiness.recognizer")
                }
                LabeledContent("settings.speechEngine", value: environment.dictation.recognizerName)
            }
            Section {
                NavigationLink("languages.manage.title") { LanguageManagementView() }
            } footer: {
                Text("readiness.appleLanguages.path")
            }
            Section {
                NavigationLink("settings.voices") { VoiceSettingsView() }
            } footer: {
                Text("readiness.voices.path")
            }
        }
        .navigationTitle("readiness.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.refresh(dictation: environment.dictation, languages: Self.languages(translate)) }
    }

    /// The languages that matter right now: the translate screen's pair and the device language.
    static func languages(_ translate: TranslateModel) -> [Language] {
        var result: [Language] = []
        for language in [translate.effectiveSource, translate.target, Preferences.userLanguage()].compactMap({ $0 })
        where !result.contains(language) {
            result.append(language)
        }
        return result
    }
}
