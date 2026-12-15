import Testing
import Foundation
import FTCore
@testable import ZeroTranslator

@MainActor
@Suite struct CameraTranslateModelTests {
    private func makeModel() -> (CameraTranslateModel, FakeTranslationEngine) {
        let engine = FakeTranslationEngine(.appleStandard, delay: .milliseconds(1))
        let translator = ScanTranslator(registry: EngineRegistry(engines: [engine]))
        let model = CameraTranslateModel(translator: translator) { (Language("ja"), .korean) }
        return (model, engine)
    }

    @Test func stableLinesGetTranslatedInPageOrder() async {
        let (model, _) = makeModel()
        let t0 = Date()
        let frame = [RecognizedText(text: "ラーメン", top: 0.5), RecognizedText(text: "餃子 6個", top: 0.7)]
        model.ingest(frame, now: t0)
        #expect(model.lines.isEmpty)
        model.ingest(frame, now: t0.addingTimeInterval(0.6))
        await model.waitForIdle()
        #expect(model.lines.map(\.original) == ["ラーメン", "餃子 6個"])
        #expect(model.lines.allSatisfy { $0.translation?.hasPrefix("[STD] ko:") == true })
    }

    @Test func reappearingLineIsNotTranslatedAgain() async {
        let (model, engine) = makeModel()
        let t0 = Date()
        let frame = [RecognizedText(text: "ラーメン", top: 0.5)]
        model.ingest(frame, now: t0)
        model.ingest(frame, now: t0.addingTimeInterval(0.6))
        await model.waitForIdle()
        model.ingest([], now: t0.addingTimeInterval(1))
        model.ingest(frame, now: t0.addingTimeInterval(1.1))
        model.ingest(frame, now: t0.addingTimeInterval(1.7))
        await model.waitForIdle()
        #expect(engine.translateCount == 1)
        #expect(model.lines.first?.translation != nil)
    }

    @Test func pausedModelIgnoresNewFrames() async {
        let (model, _) = makeModel()
        model.togglePause()
        let t0 = Date()
        model.ingest([RecognizedText(text: "ラーメン", top: 0.5)], now: t0)
        model.ingest([RecognizedText(text: "ラーメン", top: 0.5)], now: t0.addingTimeInterval(1))
        #expect(model.lines.isEmpty)
    }
}
