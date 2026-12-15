import AVFoundation
import MediaPlayer
import SwiftUI

/// Plays a saved recording (F27): play/pause, seeking, ±15 s, speed, the sentence being heard,
/// and lock-screen controls. Shared by recordings and saved conversations with audio.
@MainActor
@Observable
final class RecordingPlayer: NSObject, AVAudioPlayerDelegate {
    static let speeds: [Float] = [0.75, 1, 1.25, 1.5, 2]

    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var rate: Float = 1
    /// The sentence whose start time was most recently passed.
    private(set) var currentSegmentID: UUID?

    let title: String
    private let url: URL
    private let segments: [(id: UUID, start: TimeInterval)]
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var commandTargets: [(MPRemoteCommand, Any)] = []

    init(url: URL, title: String, segments: [RecordingSegment]) {
        self.url = url
        self.title = title
        self.segments = segments.map { ($0.id, $0.start) }.sorted { $0.start < $1.start }
        super.init()
    }

    /// Opens the file lazily so showing the screen costs nothing until the user plays.
    private func prepare() -> AVAudioPlayer? {
        if let player { return player }
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.enableRate = true
        player.rate = rate
        player.delegate = self
        player.prepareToPlay()
        self.player = player
        duration = player.duration
        return player
    }

    func loadDuration() {
        _ = prepare()
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func play() {
        guard let player = prepare() else { return }
        // Playback only: the recording session's play-and-record category would keep the mic route open.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        startTicking()
        installRemoteCommands()
        updateNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        tick()
        updateNowPlaying()
    }

    func stop() {
        player?.stop()
        isPlaying = false
        ticker?.cancel()
        removeRemoteCommands()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func seek(to time: TimeInterval) {
        guard let player = prepare() else { return }
        player.currentTime = min(max(time, 0), player.duration)
        tick()
        updateNowPlaying()
    }

    func skip(by seconds: TimeInterval) {
        seek(to: (player?.currentTime ?? currentTime) + seconds)
    }

    /// Starts playing from a sentence (tapping it in the transcript).
    func play(from segment: RecordingSegment) {
        seek(to: segment.start)
        if !isPlaying { play() }
    }

    func setRate(_ value: Float) {
        rate = value
        player?.rate = value
        updateNowPlaying()
    }

    // MARK: - Progress

    private func startTicking() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func tick() {
        guard let player else { return }
        currentTime = player.currentTime
        let id = segments.last { $0.start <= currentTime + 0.05 }?.id
        if id != currentSegmentID { currentSegmentID = id }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.ticker?.cancel()
            self.currentTime = self.duration
            self.updateNowPlaying()
        }
    }

    // MARK: - Lock screen

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player?.currentTime ?? currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0,
        ]
    }

    private func installRemoteCommands() {
        guard commandTargets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.preferredIntervals = [15]
        func add(_ command: MPRemoteCommand, _ action: @escaping @MainActor (MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            let target = command.addTarget { event in
                MainActor.assumeIsolated { action(event) }
                return .success
            }
            commandTargets.append((command, target))
        }
        add(center.playCommand) { [weak self] _ in self?.play() }
        add(center.pauseCommand) { [weak self] _ in self?.pause() }
        add(center.togglePlayPauseCommand) { [weak self] _ in self?.toggle() }
        add(center.skipBackwardCommand) { [weak self] _ in self?.skip(by: -15) }
        add(center.skipForwardCommand) { [weak self] _ in self?.skip(by: 15) }
        add(center.changePlaybackPositionCommand) { [weak self] event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { self?.seek(to: event.positionTime) }
        }
    }

    private func removeRemoteCommands() {
        for (command, target) in commandTargets { command.removeTarget(target) }
        commandTargets.removeAll()
    }
}

/// Play/pause, a draggable position, ±15 s and speed, pinned under a recording's transcript.
struct RecordingPlayerBar: View {
    @Bindable var player: RecordingPlayer
    @State private var scrubbing: TimeInterval?

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Slider(value: Binding(get: { scrubbing ?? player.currentTime },
                                  set: { scrubbing = $0 }),
                   in: 0...max(player.duration, 0.1)) { editing in
                if !editing, let scrubbing {
                    player.seek(to: scrubbing)
                    self.scrubbing = nil
                }
            }
            .accessibilityLabel(Text("player.position"))
            HStack {
                Text(verbatim: RecordingExport.timestamp(scrubbing ?? player.currentTime))
                Spacer()
                Text(verbatim: RecordingExport.timestamp(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            HStack(spacing: Spacing.l) {
                Menu {
                    ForEach(RecordingPlayer.speeds, id: \.self) { speed in
                        Button {
                            player.setRate(speed)
                        } label: {
                            if speed == player.rate { Label(Self.speedText(speed), systemImage: "checkmark") }
                            else { Text(verbatim: Self.speedText(speed)) }
                        }
                    }
                } label: {
                    Text(verbatim: Self.speedText(player.rate))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text("player.speed"))
                Button { player.skip(by: -15) } label: {
                    Image(systemName: "gobackward.15").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("player.back15"))
                Button { player.toggle() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title)
                        .frame(width: 56, height: 56)
                        .background(Color.accentColor, in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel(Text(player.isPlaying ? "player.pause" : "player.play"))
                .accessibilityIdentifier("player.toggle")
                Button { player.skip(by: 15) } label: {
                    Image(systemName: "goforward.15").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("player.forward15"))
                Color.clear.frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(.bar)
    }

    private static func speedText(_ speed: Float) -> String {
        // 0.75 → "0.75×", 1.5 → "1.5×", 2 → "2×"
        var text = String(format: "%.2f", speed)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text + "×"
    }
}
