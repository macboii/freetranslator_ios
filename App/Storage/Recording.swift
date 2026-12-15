import Foundation
import AVFoundation
import SwiftData
import FTCore

/// One sentence of a recording: when it started, what was said, and its translation (F27).
struct RecordingSegment: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var start: TimeInterval
    var original: String
    var translation: String?
    var engine: String?
    var bookmarked = false
    /// What the recognizer wrote, kept when AI correction changed `original` (tap to see or undo).
    var heard: String?
    /// The language this sentence was spoken in, when a recording mixes languages.
    var language: String?

    /// Translations into languages other than the recording's main one ("translate into another
    /// language"): code → text. The main target stays in `translation` for compatibility.
    var translations: [String: String]?

    var isAICorrected: Bool { heard != nil }

    func translation(in code: String, primary: String) -> String? {
        code == primary ? translation : translations?[code]
    }

    mutating func setTranslation(_ text: String?, in code: String, primary: String) {
        if code == primary {
            translation = text
        } else {
            var all = translations ?? [:]
            all[code] = text
            translations = all.isEmpty ? nil : all
        }
    }

    /// The sentence changed: every language version is translated again.
    mutating func clearTranslations() {
        translation = nil
        engine = nil
        translations = nil
    }
}

/// AI summary sections, made on Apple Intelligence devices only.
struct RecordingSummary: Codable, Equatable, Sendable {
    var summary: String
    var keyPoints: [String]
    var actionItems: [String]
}

/// Files and text for a finished recording. Audio lives in Application Support/Recordings,
/// never leaves the device unless the user shares it.
@MainActor
final class RecordingStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "Recordings", directoryHint: .isDirectory)
    }

    /// Recording goes to CAF while in progress: unlike M4A it stays readable if the app is killed.
    static func newAudioURL(id: UUID) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "\(id.uuidString).caf")
    }

    /// Free space check before a long recording (about 15 MB per hour plus headroom).
    static var hasRoomForLongRecording: Bool {
        let values = try? URL.applicationSupportDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values?.volumeAvailableCapacityForImportantUsage else { return true }
        return available > 300 * 1_000_000
    }

    /// Converts the in-progress CAF to a compact, shareable M4A and points the item at it.
    func finalizeAudio(of recording: RecordingItem) async {
        guard let name = recording.audioFileName, name.hasSuffix(".caf") else { return }
        let source = Self.directory.appending(path: name)
        let target = Self.directory.appending(path: name.replacingOccurrences(of: ".caf", with: ".m4a"))
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        if await Self.export(source, to: target) {
            try? FileManager.default.removeItem(at: source)
            recording.audioFileName = target.lastPathComponent
            try? context.save()
        }
    }

    @concurrent
    private nonisolated static func export(_ source: URL, to target: URL) async -> Bool {
        try? FileManager.default.removeItem(at: target)
        guard let session = AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetAppleM4A)
        else { return false }
        do {
            try await session.export(to: target, as: .m4a)
            return true
        } catch {
            return false
        }
    }

    /// Recordings interrupted by a crash or force quit: keep what was saved and finish the file.
    func recoverInterrupted() async {
        let descriptor = FetchDescriptor<RecordingItem>(predicate: #Predicate { $0.inProgress })
        for item in (try? context.fetch(descriptor)) ?? [] {
            item.inProgress = false
            if let url = audioURL(for: item),
               let duration = try? await AVURLAsset(url: url).load(.duration).seconds, duration.isFinite {
                item.duration = max(item.duration, duration)
            }
            try? context.save()
            await finalizeAudio(of: item)
        }
    }

    func audioURL(for recording: RecordingItem) -> URL? {
        guard let name = recording.audioFileName else { return nil }
        let url = Self.directory.appending(path: name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func audioSize(for recording: RecordingItem) -> Int64 {
        guard let url = audioURL(for: recording),
              let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        else { return 0 }
        return size.int64Value
    }

    func save(_ recording: RecordingItem) {
        context.insert(recording)
        try? context.save()
    }

    /// Keeps the transcript, frees the space.
    func deleteAudio(of recording: RecordingItem) {
        if let url = audioURL(for: recording) { try? FileManager.default.removeItem(at: url) }
        recording.audioFileName = nil
        try? context.save()
    }

    func delete(_ recording: RecordingItem) {
        deleteAudio(of: recording)
        context.delete(recording)
        try? context.save()
    }
}
