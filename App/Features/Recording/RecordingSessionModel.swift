import AVFoundation
import FTCore

/// A live recording (F27): audio to a crash-safe file while speech is transcribed sentence by sentence
/// (a pause ends a sentence) and each sentence is translated as soon as it is done.
///
/// 60-minute guarantee (1.0): the item is saved at start and every few seconds, so a crash loses at
/// most a few seconds; phone calls and Siri pause and then resume automatically; unplugging
/// headphones keeps recording on the built-in mic. Past 60 minutes recording continues unguaranteed.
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
    /// Recording continues even if transcription keeps failing; the UI says so.
    private(set) var transcriptionStopped = false
    /// Shown before starting when free space is low.
    private(set) var lowStorage = !RecordingStore.hasRoomForLongRecording
    /// The guarantee covers the first hour; the UI notes when it has passed.
    var pastGuaranteedLength: Bool { elapsed > 60 * 60 }

    /// What is being said now: the transcript after the last sentence already split off.
    var liveText: String { dictation.isActive ? Self.remainder(of: dictation.text, after: committed) : "" }
    var isTranslating: Bool { target != nil }

    let dictation: Dictation
    /// Hot devices keep recording and transcribing; translation waits and catches up later.
    @ObservationIgnored var budget: () -> DeviceBudget = {
        DeviceBudget(memoryBytes: ProcessInfo.processInfo.physicalMemory, heat: .nominal)
    }
    private let registry: EngineRegistry
    private let router = EngineRouter()
    private let store: RecordingStore
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var draft: RecordingItem?
    @ObservationIgnored private var clock: Task<Void, Never>?
    @ObservationIgnored private var segmentStart: TimeInterval = 0
    @ObservationIgnored private var consecutiveErrors = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var pausedByInterruption = false
    @ObservationIgnored private var lastSave = Date.distantPast
    /// Transcript of the current listening session already turned into sentences.
    private var committed = ""
    @ObservationIgnored private var lastHeard = ""
    @ObservationIgnored private var lastChange = Date()
    /// A pause this long ends a sentence. The recognizer keeps running, so no words are lost
    /// between sentences (restarting it per sentence dropped words at the boundaries).
    static let sentencePause: TimeInterval = 1.2
    static let maxConsecutiveErrors = 5
    static let saveInterval: TimeInterval = 5

    /// `target == nil` records a same-language transcript without translation.
    init(source: Language, target: Language?, dictation: Dictation, registry: EngineRegistry, store: RecordingStore) {
        self.source = source
        self.target = target
        self.dictation = dictation
        self.registry = registry
        self.store = store
    }

    func start(title: String) async {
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
            let item = RecordingItem(id: id, title: title, duration: 0, sourceLanguage: source.code,
                                     targetLanguage: (target ?? source).code,
                                     audioFileName: url.lastPathComponent, segments: [])
            item.inProgress = true
            store.save(item)
            draft = item
        } catch {
            state = .failed(String(localized: "voice.error.audio"))
            return
        }
        state = .recording
        observeAudioSession()
        startClock()
        listen()
    }

    func togglePause() {
        switch state {
        case .recording: pause()
        case .paused: resume()
        default: break
        }
    }

    /// Marks the newest sentence as important.
    func bookmarkLatest() {
        guard let index = segments.indices.last else { return }
        segments[index].bookmarked.toggle()
        persist(force: true)
    }

    /// Stops and saves under `title`. Returns the saved item, or nil when nothing was recorded.
    func finish(title: String) -> RecordingItem? {
        guard state == .recording || state == .paused, let draft else { return nil }
        state = .saving
        stopObserving()
        dictation.stop()
        clock?.cancel()
        let duration = recorder?.currentTime ?? elapsed
        recorder?.stop()
        recorder = nil
        // Keep a sentence still being spoken.
        let pending = Self.remainder(of: dictation.text, after: committed)
        if !pending.isEmpty {
            segments.append(RecordingSegment(start: segmentStart, original: pending))
        }
        elapsed = max(duration, elapsed)
        draft.title = title
        draft.inProgress = false
        persist(force: true)
        catchUpTranslations()
        let store = store
        Task { await store.finalizeAudio(of: draft) }
        return draft
    }

    func discard() {
        stopObserving()
        dictation.cancel()
        clock?.cancel()
        recorder?.stop()
        recorder?.deleteRecording()
        recorder = nil
        if let draft { store.delete(draft) }
        draft = nil
        state = .ready
    }

    /// Translations that could not run in the background are done when the app is active again.
    func catchUpTranslations() {
        guard let target else { return }
        for segment in segments where segment.translation == nil {
            Task { await translate(segment.id, text: segment.original, target: target) }
        }
    }

    // MARK: Private

    private func pause() {
        recorder?.pause()
        dictation.stop()
        state = .paused
        persist(force: true)
    }

    private func resume() {
        try? AudioSessionController.activate()
        recorder?.record()
        state = .recording
        listen()
    }

    private func startClock() {
        clock = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                if let recorder { elapsed = recorder.currentTime }
                splitOnPause()
                persist(force: false)
            }
        }
    }

    /// Saves the transcript so a crash loses at most `saveInterval` seconds.
    private func persist(force: Bool) {
        guard let draft, force || Date().timeIntervalSince(lastSave) >= Self.saveInterval else { return }
        draft.segments = segments
        draft.duration = elapsed
        try? store.context.save()
        lastSave = Date()
    }

    /// One long listening session (manual ending); sentences are split off on pauses by
    /// `splitOnPause`. A session only ends on its own after an error or long silence, then restarts.
    private func listen() {
        guard state == .recording, !transcriptionStopped else { return }
        segmentStart = recorder?.currentTime ?? elapsed
        committed = ""
        lastHeard = ""
        dictation.start(language: source, onEnd: { [weak self] in
            guard let self, self.state == .recording else { return }
            if self.dictation.lastEndedWithError {
                self.consecutiveErrors += 1
                guard self.consecutiveErrors < Self.maxConsecutiveErrors else {
                    self.transcriptionStopped = true
                    return
                }
                // Back off briefly so a failing recognizer does not spin.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(500))
                    self.listen()
                }
            } else {
                self.consecutiveErrors = 0
                self.listen()
            }
        }) { [weak self] text in
            guard let self else { return }
            let rest = Self.remainder(of: text, after: self.committed)
            self.committed = ""
            if !rest.isEmpty { self.append(rest) }
        }
    }

    /// Turns the words heard since the last sentence into a sentence once the speaker pauses.
    private func splitOnPause(now: Date = .now) {
        guard dictation.isActive else { return }
        let heard = dictation.text
        if heard != lastHeard {
            lastHeard = heard
            lastChange = now
            return
        }
        guard now.timeIntervalSince(lastChange) >= Self.sentencePause else { return }
        let sentence = Self.remainder(of: heard, after: committed)
        guard !sentence.isEmpty else { return }
        committed = heard
        append(sentence)
        segmentStart = recorder?.currentTime ?? elapsed
    }

    /// The part of a cumulative transcript after what was already used.
    static func remainder(of text: String, after used: String) -> String {
        let rest = text.hasPrefix(used) ? String(text.dropFirst(used.count)) : String(text.dropFirst(min(used.count, text.count)))
        return rest.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func append(_ text: String) {
        let segment = RecordingSegment(start: segmentStart, original: text)
        segments.append(segment)
        persist(force: true)
        guard let target, budget().translateRecordingLive else { return }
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
        persist(force: false)
    }

    // MARK: Interruptions

    private func observeAudioSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                            queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init)
            let shouldResume = ((note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                .map(AVAudioSession.InterruptionOptions.init)?.contains(.shouldResume)) ?? false
            MainActor.assumeIsolated { self?.handleInterruption(type, shouldResume: shouldResume) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil,
                                            queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                .flatMap(AVAudioSession.RouteChangeReason.init)
            MainActor.assumeIsolated { self?.handleRouteChange(reason) }
        })
    }

    private func stopObserving() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }

    /// Calls and Siri take the microphone; pick up again when they are done.
    private func handleInterruption(_ type: AVAudioSession.InterruptionType?, shouldResume: Bool) {
        switch type {
        case .began where state == .recording:
            pausedByInterruption = true
            pause()
        case .ended where pausedByInterruption:
            pausedByInterruption = false
            // Resume even without the hint: a recording the user did not pause should keep going.
            _ = shouldResume
            resume()
        default:
            break
        }
    }

    /// Unplugging headphones switches to the built-in mic; restart listening on the new route.
    private func handleRouteChange(_ reason: AVAudioSession.RouteChangeReason?) {
        guard state == .recording, reason == .oldDeviceUnavailable || reason == .newDeviceAvailable else { return }
        if recorder?.isRecording == false { recorder?.record() }
        dictation.stop()
        listen()
    }
}
