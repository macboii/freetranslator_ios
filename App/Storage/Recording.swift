import Foundation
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

    static func newAudioURL(id: UUID) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "\(id.uuidString).m4a")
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
