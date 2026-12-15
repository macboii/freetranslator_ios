import Testing
import Foundation
@testable import FTCore

@Suite struct DeviceBudgetTests {
    let gb: UInt64 = 1_073_741_824

    @Test func roomyCoolDeviceGetsEverything() {
        let budget = DeviceBudget(memoryBytes: 8 * gb, heat: .nominal)
        #expect(budget.cameraMaxLines == 12)
        #expect(budget.maxComparisonEngines == 3)
        #expect(budget.documentPagesPerPart == 20)
        #expect(budget.translateRecordingLive)
        #expect(budget.allowsOnDeviceAI)
        #expect(!budget.isThrottled)
    }

    @Test func fourGigabyteDeviceDoesLessAtOnce() {
        let budget = DeviceBudget(memoryBytes: 4 * gb, heat: .nominal)
        #expect(budget.cameraMaxLines == 8)
        #expect(budget.maxComparisonEngines == 1)
        #expect(budget.documentPagesPerPart == 10)
        #expect(budget.translateRecordingLive)
        #expect(!budget.isThrottled)
    }

    @Test func hotDeviceBacksOffButKeepsRecording() {
        let budget = DeviceBudget(memoryBytes: 8 * gb, heat: .serious)
        #expect(budget.isThrottled)
        #expect(budget.maxComparisonEngines == 0)
        #expect(!budget.translateRecordingLive)
        #expect(!budget.allowsOnDeviceAI)
        #expect(budget.cameraSettleSeconds == 1.0)
    }

    @Test func criticalHeatIsTheMostConservative() {
        let budget = DeviceBudget(memoryBytes: 4 * gb, heat: .critical)
        #expect(budget.cameraMaxLines == 4)
        #expect(budget.documentPagesPerPart == 5)
        #expect(budget.cameraSettleSeconds == 1.5)
    }
}
