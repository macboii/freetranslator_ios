import Testing
import Foundation
@testable import FTCore

@Suite struct TextStabilizerTests {
    let t0 = Date(timeIntervalSince1970: 1000)

    @Test func lineAppearsOnlyAfterHalfASecond() {
        var stabilizer = TextStabilizer()
        let frame = [RecognizedText(text: "Ramen", top: 0.2)]
        #expect(stabilizer.update(frame, now: t0).isEmpty)
        #expect(stabilizer.update(frame, now: t0.addingTimeInterval(0.3)).isEmpty)
        #expect(stabilizer.update(frame, now: t0.addingTimeInterval(0.6)).map(\.text) == ["Ramen"])
    }

    @Test func flickeringLineRestartsItsTimer() {
        var stabilizer = TextStabilizer()
        _ = stabilizer.update([RecognizedText(text: "Ramen", top: 0.2)], now: t0)
        _ = stabilizer.update([], now: t0.addingTimeInterval(0.3))
        let out = stabilizer.update([RecognizedText(text: "Ramen", top: 0.2)], now: t0.addingTimeInterval(0.6))
        #expect(out.isEmpty)
    }

    @Test func sortedTopToBottomAndDeduplicated() {
        var stabilizer = TextStabilizer(requiredDuration: 0)
        let out = stabilizer.update([
            RecognizedText(text: "Gyoza  6", top: 0.6),
            RecognizedText(text: "Ramen", top: 0.2),
            RecognizedText(text: "ramen", top: 0.8),
            RecognizedText(text: "Beer", top: 0.4),
        ], now: t0)
        #expect(out.map(\.text) == ["Ramen", "Beer", "Gyoza 6"])
    }

    @Test func noiseIsDropped() {
        var stabilizer = TextStabilizer(requiredDuration: 0)
        let out = stabilizer.update([
            RecognizedText(text: "—", top: 0.1),
            RecognizedText(text: "a", top: 0.2),
            RecognizedText(text: "900", top: 0.3),
            RecognizedText(text: "餃", top: 0.4),
            RecognizedText(text: "Menu", top: 0.5),
        ], now: t0)
        #expect(out.map(\.text) == ["餃", "Menu"])
    }

    @Test func capsAtMaxItems() {
        var stabilizer = TextStabilizer(requiredDuration: 0, maxItems: 3)
        let frame = (0..<10).map { RecognizedText(text: "Item \($0) word", top: Double($0) / 10) }
        #expect(stabilizer.update(frame, now: t0).count == 3)
    }
}
