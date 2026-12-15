import Testing
@testable import FTCore

private let koEn = LanguagePair(source: .korean, target: .english)

@Suite struct EngineRouterTests {
    let router = EngineRouter()

    @Test func appleIntelligenceDeviceUsesHighFidelityAndOffersOthersForComparison() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .appleStandard: .ready,
            .mlKit: .ready,
            .foundationModels: .ready,
        ])
        #expect(plan.primary == .appleHighFidelity)
        // Foundation Models never translates by default.
        #expect(plan.alternatives == [.appleStandard, .mlKit])
    }

    @Test func olderDeviceFallsBackToStandard() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .unsupported,
            .appleStandard: .ready,
            .mlKit: .needsDownload,
        ])
        #expect(plan.primary == .appleStandard)
        #expect(plan.alternatives.isEmpty)
        #expect(plan.downloadable == [.mlKit])
    }

    @Test func mlKitOnlyLanguageRoutesToMLKit() {
        let pair = LanguagePair(source: .korean, target: Language("da"))
        let plan = router.route(pair, statuses: [
            .appleHighFidelity: .unsupported,
            .appleStandard: .unsupported,
            .mlKit: .ready,
        ])
        #expect(plan.primary == .mlKit)
    }

    @Test func nothingReadyMeansNotTranslatable() {
        let plan = router.route(koEn, statuses: [.appleStandard: .needsDownload])
        #expect(plan.primary == nil)
        #expect(!plan.isTranslatable)
        #expect(plan.downloadable == [.appleStandard])
    }

    @Test func identityPairIsNotTranslated() {
        let plan = router.route(LanguagePair(source: .korean, target: .korean),
                                statuses: [.appleStandard: .ready])
        #expect(plan.primary == nil)
    }

    @Test func preferredEngineMovesFirstWhenReady() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .appleStandard: .ready,
            .mlKit: .ready,
        ], preferred: .mlKit)
        #expect(plan.primary == .mlKit)
        #expect(plan.alternatives == [.appleHighFidelity, .appleStandard])
    }

    @Test func preferredEngineIgnoredWhenNotReady() {
        let plan = router.route(koEn, statuses: [
            .appleStandard: .ready,
            .mlKit: .needsDownload,
        ], preferred: .mlKit)
        #expect(plan.primary == .appleStandard)
    }

    @Test func localModelsSitBetweenAppleAndMLKit() {
        let plan = router.route(koEn, statuses: [
            .appleStandard: .ready,
            .localModel(id: "index-2b"): .ready,
            .mlKit: .ready,
        ])
        #expect(plan.primary == .appleStandard)
        #expect(plan.alternatives == [.localModel(id: "index-2b"), .mlKit])
    }

    @Test func keyboardUsesAppleStandardOnlyAndNoComparison() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .appleStandard: .ready,
            .mlKit: .ready,
            .foundationModels: .ready,
            .localModel(id: "index-2b"): .ready,
        ], context: .keyboard)
        #expect(plan.primary == .appleStandard)
        #expect(plan.alternatives.isEmpty)
        #expect(plan.downloadable.isEmpty)
    }

    @Test func cameraPrefersLowLatencyAndSkipsHeavyEngines() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .appleStandard: .ready,
            .localModel(id: "index-2b"): .ready,
        ], context: .camera)
        #expect(plan.primary == .appleStandard)
        #expect(plan.alternatives.isEmpty)
    }

    @Test func cameraCanStillUseMLKitForMLKitOnlyLanguages() {
        let plan = router.route(LanguagePair(source: Language("da"), target: .korean),
                                statuses: [.mlKit: .ready], context: .camera)
        #expect(plan.primary == .mlKit)
    }

    @Test func keyboardNeverUsesMLKit() {
        let plan = router.route(LanguagePair(source: .korean, target: Language("da")),
                                statuses: [.mlKit: .ready], context: .keyboard)
        #expect(plan.primary == nil)
    }

    @Test func voiceDoesNotOfferComparison() {
        let plan = router.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .appleStandard: .ready,
        ], context: .voice)
        #expect(plan.primary == .appleHighFidelity)
        #expect(plan.alternatives.isEmpty)
    }

    @Test func customPriorityIsRespected() {
        let fmFirst = EngineRouter(priority: [.foundationModels, .appleHighFidelity, .appleStandard, .mlKit])
        let plan = fmFirst.route(koEn, statuses: [
            .appleHighFidelity: .ready,
            .foundationModels: .ready,
        ])
        #expect(plan.primary == .foundationModels)
        #expect(plan.alternatives == [.appleHighFidelity])
    }
}
