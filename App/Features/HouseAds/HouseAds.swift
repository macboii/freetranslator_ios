import SwiftUI
import StoreKit
import FTCore

/// The developer's own apps (F11). Data ships in the bundle (`HouseAds.json`): nothing is fetched,
/// nothing is counted, and nothing appears on translating screens.
struct HouseAd: Decodable, Identifiable, Equatable {
    let id: String
    /// App Store numeric ID, e.g. "1234567890".
    let appStoreID: String
    let name: [String: String]
    let tagline: [String: String]
    /// Optional asset catalog image name for the app icon.
    let icon: String?

    func localized(_ table: [String: String]) -> String {
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        // "zh-Hant" / "zh-Hans" before plain "zh".
        let script = Locale.current.language.script?.identifier
        let full = script.map { "\(code)-\($0)" }
        return full.flatMap { table[$0] } ?? table[code] ?? table["en"] ?? table.values.first ?? ""
    }
}

enum HouseAdPlacement: String {
    case settings
    case historyFooter
    case reviewSummary
}

@MainActor
enum HouseAds {
    static let all: [HouseAd] = {
        guard let url = Bundle.main.url(forResource: "HouseAds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let ads = try? JSONDecoder().decode([HouseAd].self, from: data) else { return [] }
        return ads.filter { !$0.appStoreID.isEmpty }
    }()

    private static let hiddenKey = "houseAds.hiddenUntil"

    /// One ad per placement, rotating daily so the same card is not always shown.
    static func ad(for placement: HouseAdPlacement, now: Date = .now) -> HouseAd? {
        guard !all.isEmpty, !isHidden(placement, now: now) else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: now) ?? 0
        return all[day % all.count]
    }

    static func hide(_ placement: HouseAdPlacement, days: Int = 30, now: Date = .now) {
        var map = UserDefaults.standard.dictionary(forKey: hiddenKey) as? [String: Date] ?? [:]
        map[placement.rawValue] = Calendar.current.date(byAdding: .day, value: days, to: now)
        UserDefaults.standard.set(map, forKey: hiddenKey)
    }

    private static func isHidden(_ placement: HouseAdPlacement, now: Date) -> Bool {
        let map = UserDefaults.standard.dictionary(forKey: hiddenKey) as? [String: Date] ?? [:]
        return (map[placement.rawValue] ?? .distantPast) > now
    }
}

/// A quiet card in the style of a list row, marked "Ad", with a hide button.
struct HouseAdCard: View {
    let placement: HouseAdPlacement
    @State private var ad: HouseAd?
    @State private var showStore = false

    var body: some View {
        Group {
            if let ad {
                HStack(spacing: Spacing.s) {
                    if let icon = ad.icon {
                        Image(icon)
                            .resizable()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Spacing.xxs) {
                            Text(ad.localized(ad.name)).font(.subheadline.weight(.semibold))
                            Text("houseAd.label")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 4)
                                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 4))
                                .foregroundStyle(.secondary)
                        }
                        Text(ad.localized(ad.tagline)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Button("houseAd.view") { showStore = true }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                    Menu {
                        Button("houseAd.hide", systemImage: "eye.slash") {
                            HouseAds.hide(placement)
                            withAnimation { self.ad = nil }
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 32, height: 44)
                    }
                    .accessibilityLabel(Text("action.more"))
                }
                .padding(Spacing.s)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .appStoreOverlay(isPresented: $showStore) {
                    SKOverlay.AppConfiguration(appIdentifier: ad.appStoreID, position: .bottom)
                }
            }
        }
        .onAppear { ad = HouseAds.ad(for: placement) }
    }
}
