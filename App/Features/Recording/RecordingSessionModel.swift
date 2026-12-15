import AVFoundation
import FTCore

/// A live recording (F27): audio to an .m4a file while speech is transcribed sentence by sentence
/// (a pause ends a sentence) and each sentence is translated as soon as it is done.
@MainActor
@Observable
final class RecordingSessionModel {
    enum State: Equatable { case ready, recording, paused, saving, failed(String) }

    let id = UUID()
    let source: Language
    let target: Language?
    private(set) var state: State = .ready
    private(set) var segments: [RecordingSegment] = []
    private(set) var elapsed: TimeInterval = 0

    var liveText: String { dictation.isActive ? dictation.text : "" }
    var isTranslating: Bool { target != nil }

    let dictation: Dictation
    private let registry: EngineRegistry
    private let router = EngineRouter()
    private let store: RecordingStore
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var segmentStart: TimeInterval = 0

    /// `target == nil` records a same-language transcript without translation.
    init(source: Language, target: Language?, dictation: Dictation, registry: EngineRegistry, store: RecordingStore) {
        self.source = source
        self.target = target
        self.dictation = dictation
        self.registry = registry
        self.store = store
    }

    func start() async {
        guard state == .ready else { return }
        guard await SpeechPermissions.request() else {
            state = .failed(String(localized: "voice.error.permission"))
            return
        }
        do {
            try AudioSessionController.activate()
            let url = try RecordingStore.newAudioURL(id: id)
            // Voice-only compression: mono AAC at a low bitrate keeps an hour around 15–30 MB.
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 22_050,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            guard recorder.record() else { throw SpeechRecognitionError.audioUnavailable }
            self.recorder = recorder
        } catch {
            state = .failed(String(localized: "voice.error.audio"))
            return
        }
        state = .recording
        startClock()
        listen()
    }

    func togglePause() {
        switch state {
        case .recording:
            recorder?.pause()
            dictation.stop()
            state = .paused
        case .paused:
            recorder?.record()
            state = .recording
            listen()
        default:
            break
        }
    }

    /// Marks the newest sentence as important (or the one being spoken, once it lands).
    func bookmarkLatest() {
        guard let index = segments.indices.last else { return }
        segments[index].bookmarked.toggle()
    }

    func edit(_ segment: RecordingSegment, original: String) {
        guard let index = segments.firstIndex(where: { $0.id == segment.id }) else { return }
        segments[index].original = original
    }

    /// Stops and saves. Returns the saved item, or nil when nothing was recorded.
    func finish(title: String) -> RecordingItem? {
        guard state == .recording || state == .paused else { return nil }
        state = .saving
        dictation.stop()
        clock?.cancel()
        let duration = recorder?.currentTime ?? elapsed
        recorder?.stop()
        recorder = nil
        // Keep a sentence still being spoken.
        let pending = dictation.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty, segments.last?.original != pending {
            segments.append(RecordingSegment(start: segmentStart, original: pending))
        }
        let item = RecordingItem(id: id, title: title, duration: max(duration, elapsed),
                                 sourceLanguage: source.code, targetLanguage: (target ?? source).code,
                                 audioFileName: "\(id.uuidString).m4a", segments: segments)
        store.save(item)
        return item
    }

    func discard() {
        dictation.cancel()
        clock?.cancel()
        recorder?.stop()
        recorder?.deleteRecording()
        recorder = nil
        state = .ready
    }

    // MARK: Private

    private func startClock() {
        clock = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                if let recorder { elapsed = recorder.currentTime }
            }
        }
    }

    /// One sentence per listening session; each session restarts right after the previous one ends.
    private func listen() {
        guard state == .recording else { return }
        segmentStart = recorder?.currentTime ?? elapsed
        dictation.start(language: source, onEnd: { [weak self] in
            guard let self, self.state == .recording else { return }
            self.listen()
        }) { [weak self] text in
            self?.append(text)
        }
    }

    private func append(_ text: String) {
        let segment = RecordingSegment(start: segmentStart, original: text)
        segments.append(segment)
        guard let target else { return }
        Task { await translate(segment.id, text: text, target: target) }
    }

    private func translate(_ id: UUID, text: String, target: Language) async {
        let pair = LanguagePair(source: source, target: target)
        let plan = router.route(pair, statuses: await registry.statuses(for: pair), context: .conversation)
        guard let engine = plan.primary,
              let output = try? await registry.translate(text, pair: pair, with: engine),
              let index = segments.firstIndex(where: { $0.id == id }) else { return }
        segments[index].translation = output
        segments[index].engine = engine.description
    }
}
