import Testing
import CoreGraphics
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

/// Photo translation joins printed lines into paragraphs before translating (user report 2026-12-15).
@Suite struct PhotoParagraphTests {
    typealias Line = PhotoTranslateModel.RecognizedLine

    @Test func headlineLinesBecomeOneParagraphAndScrapsAreDropped() {
        let h: CGFloat = 0.04
        let lines = [
            Line(text: "CN", rect: CGRect(x: 0.05, y: 0.02, width: 0.06, height: 0.03), confidence: 0.4),
            Line(text: "A few i don't", rect: CGRect(x: 0.1, y: 0.30, width: 0.5, height: h)),
            Line(text: "respect 'in the", rect: CGRect(x: 0.1, y: 0.30 + 1.2 * h, width: 0.55, height: h)),
            Line(text: "slightest':", rect: CGRect(x: 0.1, y: 0.30 + 2.4 * h, width: 0.4, height: h)),
            Line(text: "Trump on G20", rect: CGRect(x: 0.1, y: 0.30 + 3.6 * h, width: 0.45, height: h)),
            Line(text: "leaders", rect: CGRect(x: 0.1, y: 0.30 + 4.8 * h, width: 0.3, height: h)),
            // Small caption far below, different size: its own block.
            Line(text: "Updated 5 min ago", rect: CGRect(x: 0.1, y: 0.80, width: 0.3, height: 0.02)),
        ]
        let paragraphs = PhotoTranslateModel.paragraphs(from: lines)
        #expect(paragraphs.map(\.text) == ["A few i don't respect 'in the slightest': Trump on G20 leaders", "Updated 5 min ago"])
    }

    @Test func hyphenatedWordsAndCJKJoinWithoutSpaces() {
        let lines = [
            Line(text: "inter-", rect: CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.04)),
            Line(text: "national", rect: CGRect(x: 0.1, y: 0.15, width: 0.3, height: 0.04)),
        ]
        #expect(PhotoTranslateModel.paragraphs(from: lines).map(\.text) == ["international"])
        let japanese = [
            Line(text: "駅はどこ", rect: CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.04)),
            Line(text: "ですか", rect: CGRect(x: 0.1, y: 0.15, width: 0.2, height: 0.04)),
        ]
        #expect(PhotoTranslateModel.paragraphs(from: japanese).map(\.text) == ["駅はどこですか"])
    }
}

