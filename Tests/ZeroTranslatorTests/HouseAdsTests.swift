import Foundation
import Testing
@testable import ZeroTranslator

@MainActor
@Suite struct HouseAdsTests {
    /// The bundled list decodes and every placement can show an app.
    @Test func bundledAppsAreShown() {
        #expect(HouseAds.all.contains { $0.id == "minihouse" && $0.appStoreID == "6835686054" })
        let far = Date.now.addingTimeInterval(400 * 86_400)
        #expect(HouseAds.ad(for: .historyFooter, now: far) != nil)
    }
}
