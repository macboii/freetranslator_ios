import Network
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

/// Card placements; the settings screen lists every app instead (`MoreAppRow`).
enum HouseAdPlacement: String {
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

/// When the translate screen may recommend one of the developer's apps (user decision 2026-12-16):
/// not before 5 finished translations, at most once a week, never for 30 days after the user closes it.
/// Counted on the device only (UserDefaults); nothing is sent anywhere.
enum HomePromo {
    static let minimumTranslations = 5
    static let interval: TimeInterval = 7 * 24 * 3600
    static let hiddenAfterClose: TimeInterval = 30 * 24 * 3600
    /// Shown this long, then it slides away by itself.
    static let visibleSeconds = 8

    private static let countKey = "homePromo.translations"
    private static let shownKey = "homePromo.lastShown"
    private static let hiddenKey = "homePromo.hiddenUntil"

    static func recordTranslation(_ defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: countKey) + 1, forKey: countKey)
    }

    static func isDue(_ defaults: UserDefaults = .standard, now: Date = .now) -> Bool {
        guard defaults.integer(forKey: countKey) >= minimumTranslations else { return false }
        let lastShown = defaults.object(forKey: shownKey) as? Date ?? .distantPast
        let hiddenUntil = defaults.object(forKey: hiddenKey) as? Date ?? .distantPast
        return now.timeIntervalSince(lastShown) >= interval && now >= hiddenUntil
    }

    static func markShown(_ defaults: UserDefaults = .standard, now: Date = .now) {
        defaults.set(now, forKey: shownKey)
    }

    static func close(_ defaults: UserDefaults = .standard, now: Date = .now) {
        defaults.set(now.addingTimeInterval(hiddenAfterClose), forKey: hiddenKey)
    }
}

/// Whether the device is online, so the banner never offers an App Store page that cannot open.
/// Reads the local network state only; makes no request.
@MainActor
@Observable
final class OnlineStatus {
    private(set) var isOnline = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "online-status"))
    }

    deinit { monitor.cancel() }
}

/// A small card that slides up above the translate screen's buttons: marked "Ad", closable, and "Get"
/// opens the App Store sheet over the app (StoreKit overlay, no SDK, nothing tracked).
struct HomePromoBanner: View {
    let ad: HouseAd
    let onClose: () -> Void
    @State private var showStore = false

    var body: some View {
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
                    Text(ad.localized(ad.name)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("houseAd.label")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 4)
                        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(.secondary)
                }
                Text(ad.localized(ad.tagline)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("houseAd.get") { showStore = true }
                .font(.subheadline.weight(.bold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("homePromo.get")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("action.close"))
            .accessibilityIdentifier("homePromo.close")
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
        // Anywhere on the card opens the App Store page, not only "Get".
        .contentShape(Rectangle())
        .onTapGesture { showStore = true }
        .appStoreOverlay(isPresented: $showStore) {
            SKOverlay.AppConfiguration(appIdentifier: ad.appStoreID, position: .bottom)
        }
    }
}

/// One of the developer's apps as a native list row: icon, name, tagline and a "Get" button that
/// opens the App Store page over the app (StoreKit overlay, nothing fetched before the tap).
struct MoreAppRow: View {
    let ad: HouseAd
    @State private var showStore = false

    var body: some View {
        HStack(spacing: Spacing.s) {
            if let icon = ad.icon {
                Image(icon)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12.5, style: .continuous).stroke(.separator, lineWidth: 0.5))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(ad.localized(ad.name)).font(.body.weight(.semibold))
                Text(ad.localized(ad.tagline)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button("houseAd.get") { showStore = true }
                .font(.subheadline.weight(.bold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("moreApps.get.\(ad.id)")
        }
        .padding(.vertical, Spacing.xxs)
        .appStoreOverlay(isPresented: $showStore) {
            SKOverlay.AppConfiguration(appIdentifier: ad.appStoreID, position: .bottom)
        }
    }
}

/// This app's App Store and support links. The pieces below are app-agnostic so other Appscape apps
/// can copy this file and change only these values plus `HouseAds.json`.
enum AppStoreLinks {
    static let appStoreID = "6847429872"
    static let appName = "Zero Translator"
    static let supportEmail = "contact@appscape.io"
    static let appURL = URL(string: "https://apps.apple.com/app/id\(appStoreID)")!
    static let reviewURL = URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")!
    static let privacyURL = URL(string: "https://appscape.io/zero-translator/privacy")!

    /// A mail draft with the app version, iOS version and device model filled in (nothing else).
    static var contactURL: URL {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "–") (\(info?["CFBundleVersion"] as? String ?? "–"))"
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: "\(appName) \(version)"),
            URLQueryItem(name: "body", value: "\n\n—\n\(appName) \(version) · iOS \(UIDevice.current.systemVersion) · \(model)"),
        ]
        return components.url ?? URL(string: "mailto:\(supportEmail)")!
    }
}

/// Rate, share with friends, contact: the free app's way to grow by word of mouth.
struct AppscapeSupportRows: View {
    var body: some View {
        Link(destination: AppStoreLinks.reviewURL) {
            Label("settings.rate", systemImage: "star")
        }
        ShareLink(item: AppStoreLinks.appURL) {
            Label("settings.share", systemImage: "square.and.arrow.up")
        }
        Link(destination: AppStoreLinks.contactURL) {
            Label("settings.contact", systemImage: "envelope")
        }
    }
}

/// "More Apps by Appscape": every app in `HouseAds.json`, always shown, no hiding.
struct MoreAppsSection: View {
    var body: some View {
        if !HouseAds.all.isEmpty {
            Section {
                ForEach(HouseAds.all) { MoreAppRow(ad: $0) }
            } header: {
                Text("settings.otherApps")
            } footer: {
                Text(verbatim: "Appscape Inc.")
            }
        }
    }
}
