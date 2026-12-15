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
    /// The spoken language; follows the recognizer when it switches automatically.
    private(set) var source: Language
    private(set) var target: Language?
    /// True when the spoken language is detected rather than chosen.
    let detectsLanguage: Bool
    /// Translate into this when translating is on (the user's language, or its partner).
    @ObservationIgnored private let wantsTranslation: Bool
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
    var liveText: String { dictation.isActive ? Self.words(dictation.text, after: usedWords) : "" }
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
    /// Words of the current listening session already turned into sentences.
    private var usedWords = 0
    @ObservationIgnored private var lastHeard = ""
    @ObservationIgnored private var lastChange = Date()
    /// A pause this long ends a sentence. The recognizer keeps running, so no words are lost
    /// between sentences (restarting it per sentence dropped words at the boundaries).
    static let sentencePause: TimeInterval = 1.2
    /// Recognizers that never settle words mid-session (the older one) split on a longer pause.
    static let unsettledPause: TimeInterval = 2.4
    static let maxConsecutiveErrors = 5
    static let saveInterval: TimeInterval = 5

    /// `target == nil` records a same-language transcript without translation.
    init(source: Language, target: Language?, dictation: Dictation, registry: EngineRegistry, store: RecordingStore,
         detectsLanguage: Bool = false) {
        self.source = source
        self.target = target
        self.detectsLanguage = detectsLanguage
        self.wantsTranslation = target != nil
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
        // Keep a sentence still being spoken, once: the recognizer's own final callback is ignored
        // after this (device bug 2026-12-15: the whole transcript was appended again at the end).
        let pending = Self.words(dictation.text, after: usedWords)
        usedWords = Self.wordCount(dictation.text)
        if !pending.isEmpty {
            segments.append(RecordingSegment(start: segmentStart, original: pending))
        }
        elapsed = max(duration, elapsed)
        draft.title = title
        draft.inProgress = false
        // The spoken language may have switched during recording; remaining sentences use the final one.
        draft.sourceLanguage = source.code
        draft.targetLanguage = (target ?? source).code
        persist(force: true)
        // Translation happens after the second pass (RecordingPostProcessor), not here.
        // Audio stays CAF (uncompressed, best for the second pass); the post-processor transcribes it
        // and then converts it to M4A.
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
                // A hot device goes back to one language; it takes effect when listening restarts.
                if isMixed, budget().isThrottled { dictation.simultaneousLanguages = [] }
                followLanguageSwitch()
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
        usedWords = 0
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
            guard let self, self.state == .recording || self.state == .paused else { return }
            let rest = Self.words(text, after: self.usedWords)
            self.usedWords = 0
            if !rest.isEmpty { self.append(rest) }
        }
    }

    /// Turns the words heard since the last sentence into a sentence once the speaker pauses.
    /// Only settled (finalized) words are split off, so a later revision ("Hows" → "How's") never
    /// cuts a word or repeats one. Recognizers that settle nothing until the end use a longer pause.
    private func splitOnPause(now: Date = .now) {
        guard dictation.isActive else { return }
        let heard = dictation.text
        if heard != lastHeard {
            lastHeard = heard
            lastChange = now
        }
        let paused = now.timeIntervalSince(lastChange)
        let span = (recorder?.currentTime ?? elapsed) - segmentStart
        // Settled words only; recognizers that settle nothing until the end use the whole text.
        let finalized = dictation.finalizedText
        let source = finalized.isEmpty && paused >= Self.unsettledPause ? heard : finalized
        let words = source.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let end = Self.sentenceCut(words: words, used: usedWords, paused: paused, span: span) else { return }
        let sentence = words[usedWords..<end].joined(separator: " ")
        usedWords = end
        append(sentence)
        segmentStart = recorder?.currentTime ?? elapsed
    }

    /// The recognizer switched to the language actually spoken: new sentences use it, and the
    /// translation goes to the user's language (or its partner when that is what is spoken).
    private func followLanguageSwitch() {
        // Listening in two languages at once: sentences carry their own language, the recording keeps its pair.
        guard !isMixed, let heard = dictation.language, heard != source else { return }
        source = heard
        usedWords = 0
        lastHeard = ""
        guard wantsTranslation, let current = target, current == heard else { return }
        // The chosen translation language is now what is spoken: translate into its partner instead.
        target = Preferences.partner(of: heard)
    }

    /// Spoken language → translation language: the user's own, or its partner if that is what is spoken.
    static func translationTarget(for spoken: Language, user: Language) -> Language {
        spoken == user ? Preferences.partner(of: user) : user
    }

    /// Picks the spoken language by hand ("undo" for an automatic switch).
    func pin(_ language: Language) {
        dictation.pin(language)
    }

    /// Longest a sentence may run when the speaker never pauses at a sentence end.
    static let maxSentenceSeconds: TimeInterval = 28
    /// A pause this long means the speaker stopped: whatever is settled becomes a sentence.
    static let longPause: TimeInterval = 2.5

    /// Sentence-based splitting (user decision 2026-12-15): returns the word index the next sentence
    /// ends at, or nil to keep waiting. After a pause it cuts at the last sentence end (. ? ! 。 ？ ！),
    /// keeping the rest for the next sentence; a long pause or a very long run cuts everything settled.
    static func sentenceCut(words: [String], used: Int, paused: TimeInterval, span: TimeInterval) -> Int? {
        guard words.count > used, paused >= sentencePause else { return nil }
        if let lastEnd = words.indices.last(where: { $0 >= used && endsSentence(words[$0]) }) {
            return lastEnd + 1
        }
        return paused >= longPause || span >= maxSentenceSeconds ? words.count : nil
    }

    nonisolated static func endsSentence(_ word: String) -> Bool {
        guard let last = word.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’)」』")).last else { return false }
        return ".?!。？！…".contains(last)
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    /// The words of `text` after the first `count`, joined by spaces.
    static func words(_ text: String, after count: Int) -> String {
        text.split(whereSeparator: \.isWhitespace).dropFirst(count).joined(separator: " ")
    }

    /// True while two languages are heard at once (mixed-language speech).
    private var isMixed: Bool { dictation.simultaneousLanguages.count > 1 }

    /// The language a sentence was spoken in: with two languages heard at once, the one whose
    /// script it is written in (Korean in Hangul, English in Latin letters).
    private func language(of text: String) -> Language {
        guard isMixed, let written = SpeechLanguageGuess.dominantScript(text) ?? SpeechLanguageGuess.script(ofText: text),
              let match = dictation.simultaneousLanguages.first(where: { SpeechLanguageGuess.script(of: $0) == written })
        else { return source }
        return match
    }

    private func append(_ text: String) {
        let spoken = language(of: text)
        let segment = RecordingSegment(start: segmentStart, original: text, language: isMixed ? spoken.code : nil)
        segments.append(segment)
        persist(force: true)
        // Live translation under each sentence (user request 2026-12-15). It is a draft: the second
        // pass replaces the sentences and translates the corrected text again. A hot device skips it.
        guard let target, budget().translateRecordingLive else { return }
        // A sentence already in the translation language goes into the recording's main language.
        let to = spoken == target ? (spoken == source ? Preferences.partner(of: spoken) : source) : target
        Task { await translate(segment.id, text: text, from: spoken, to: to) }
    }

    private func translate(_ id: UUID, text: String, from spoken: Language, to target: Language) async {
        let pair = LanguagePair(source: spoken, target: target)
        guard !pair.isIdentity else { return }
        // Installed engines only: a download prompt must never interrupt a recording.
        let plan = router.route(pair, statuses: await registry.statuses(for: pair), context: .conversation)
        guard let engine = plan.primary,
              let output = try? await registry.translate(text, pair: pair, with: engine),
              let index = segments.firstIndex(where: { $0.id == id }),
              segments[index].translation == nil else { return }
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
