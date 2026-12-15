import SwiftUI
import Translation
import FTCore

/// Runs Apple Translation work through a `translationTask` hosted at the app root.
///
/// `translationTask` is the only path that works on iOS 18 and the only one that can show the
/// system download sheet, so every request funnels through it, one job at a time.
@MainActor
@Observable
final class AppleTranslationBridge {
    struct Job {
        let pair: LanguagePair
        let highFidelity: Bool
        let texts: [String]
        let prepareOnly: Bool
        let continuation: CheckedContinuation<[String], Error>
    }

    private(set) var configuration: TranslationSession.Configuration?
    /// The screen hosting the translation task: the topmost one, so the system download sheet is
    /// presented from what is on screen (from the app root it crashes under a full-screen cover).
    private(set) var hosts: [String] = ["root"]
    var activeHost: String { hosts.last ?? "root" }

    func push(host id: String) {
        hosts.removeAll { $0 == id }
        hosts.append(id)
    }

    func pop(host id: String) {
        hosts.removeAll { $0 == id }
        if hosts.isEmpty { hosts = ["root"] }
    }
    @ObservationIgnored private var jobs: [Job] = []
    @ObservationIgnored private var current: Job?
    @ObservationIgnored private var configurationKey: String?

    func translate(_ texts: [String], pair: LanguagePair, highFidelity: Bool) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            jobs.append(Job(pair: pair, highFidelity: highFidelity, texts: texts,
                            prepareOnly: false, continuation: continuation))
            startNextIfIdle()
        }
    }

    func prepare(_ pair: LanguagePair) async throws {
        _ = try await withCheckedThrowingContinuation { continuation in
            jobs.append(Job(pair: pair, highFidelity: false, texts: [],
                            prepareOnly: true, continuation: continuation))
            startNextIfIdle()
        }
    }

    struct Request: Sendable {
        let texts: [String]
        let prepareOnly: Bool
    }

    /// The work for the session that just fired. `nil` if the configuration fired on its own.
    func currentRequest() -> Request? {
        current.map { Request(texts: $0.texts, prepareOnly: $0.prepareOnly) }
    }

    func complete(_ result: Result<[String], Error>) {
        guard let job = current else { return }
        finish(job, with: result)
    }

    /// Runs outside the main actor: `TranslationSession` is not Sendable, so it never leaves this call.
    nonisolated static func perform(_ request: Request, in session: TranslationSession) async -> Result<[String], Error> {
        do {
            if request.prepareOnly {
                try await session.prepareTranslation()
                return .success([])
            }
            var outputs: [String] = []
            for text in request.texts {
                outputs.append(try await session.translate(text).targetText)
            }
            return .success(outputs)
        } catch {
            return .failure(error)
        }
    }

    private func finish(_ job: Job, with result: Result<[String], Error>) {
        current = nil
        job.continuation.resume(with: result)
        startNextIfIdle()
    }

    private func startNextIfIdle() {
        guard current == nil, !jobs.isEmpty else { return }
        let job = jobs.removeFirst()
        current = job
        let key = "\(job.pair)|\(job.highFidelity)"
        if key == configurationKey, configuration != nil {
            configuration?.invalidate()
        } else {
            configurationKey = key
            configuration = Self.makeConfiguration(for: job)
        }
    }

    private static func makeConfiguration(for job: Job) -> TranslationSession.Configuration {
        let source = Locale.Language(identifier: job.pair.source.code)
        let target = Locale.Language(identifier: job.pair.target.code)
        if #available(iOS 26.4, *) {
            return TranslationSession.Configuration(
                source: source, target: target,
                preferredStrategy: job.highFidelity ? .highFidelity : .lowLatency)
        }
        return TranslationSession.Configuration(source: source, target: target)
    }
}

private struct AppleTranslationHost: ViewModifier {
    let bridge: AppleTranslationBridge
    let id: String

    func body(content: Content) -> some View {
        // Only the topmost screen runs the task. @concurrent keeps the non-Sendable session off the
        // main actor for its whole life.
        content.translationTask(bridge.activeHost == id ? bridge.configuration : nil) { @concurrent session in
            guard let request = await bridge.currentRequest() else { return }
            let result = await AppleTranslationBridge.perform(request, in: session)
            await bridge.complete(result)
        }
        .onAppear { if id != "root" { bridge.push(host: id) } }
        .onDisappear { if id != "root" { bridge.pop(host: id) } }
    }
}

extension View {
    /// The app root uses "root"; every full-screen cover or sheet that translates hosts its own.
    func appleTranslationHost(_ bridge: AppleTranslationBridge, id: String = "root") -> some View {
        modifier(AppleTranslationHost(bridge: bridge, id: id))
    }
}
