import Testing
import Foundation
import FTCore
@testable import ZeroTranslator

@MainActor
@Suite struct LanguageReadinessTests {
    @Test func loadsAllLanguagesConcurrentlyAndCaches() async {
        let slow = FakeTranslationEngine(.appleStandard, delay: .zero) { pair in
            [pair.source.code, pair.target.code].allSatisfy { ["ko", "en", "ja"].contains($0) } ? .ready
                : (pair.target.code == "da" ? .needsDownload : .unsupported)
        }
        let readiness = LanguageReadiness(registry: EngineRegistry(engines: [slow]))
        #expect(readiness.readiness(side: .target, anchor: .korean) == nil)
        await readiness.load(side: .target, anchor: .korean)
        let map = readiness.readiness(side: .target, anchor: .korean)
        #expect(map?[.english] == .ready)
        #expect(map?[Language("ja")] == .ready)
        #expect(map?[Language("da")] == .needsDownload)
        #expect(map?[Language("fr")] == nil)
        #expect(map?[.korean] == nil)
    }

    @Test func autoDetectListsTheGuessedSourceAsTarget() async {
        let engine = FakeTranslationEngine(.appleStandard, delay: .zero) { pair in
            [pair.source.code, pair.target.code].allSatisfy { ["ko", "en"].contains($0) } ? .ready : .unsupported
        }
        let readiness = LanguageReadiness(registry: EngineRegistry(engines: [engine]))
        await readiness.load(side: .target, anchor: .korean, includeAnchor: true)
        let map = readiness.readiness(side: .target, anchor: .korean, includeAnchor: true)
        #expect(map?[.korean] == .ready)
        #expect(map?[.english] == .ready)
        // A picked source still leaves itself out.
        #expect(readiness.readiness(side: .target, anchor: .korean) == nil)
    }

    @Test func invalidateClearsCache() async {
        let readiness = LanguageReadiness(registry: EngineRegistry(engines: [FakeTranslationEngine(.appleStandard)]))
        await readiness.load(side: .source, anchor: .english)
        #expect(readiness.readiness(side: .source, anchor: .english) != nil)
        readiness.invalidate()
        #expect(readiness.readiness(side: .source, anchor: .english) == nil)
    }
}
