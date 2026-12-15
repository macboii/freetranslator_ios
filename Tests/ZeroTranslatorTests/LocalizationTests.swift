import Testing
import Foundation
@testable import ZeroTranslator

/// Every UI language must translate every key; a gap shows English text mixed into that language.
@Suite struct LocalizationTests {
    static let languages = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "pt-BR", "es", "de", "fr", "vi", "th", "id"]

    /// Unit tests run hosted in the app, so the main bundle is the app.
    private var appBundle: Bundle { .main }

    @Test func allUILanguagesShip() {
        let shipped = Set(appBundle.localizations)
        for code in Self.languages {
            #expect(shipped.contains(code), "missing localization \(code)")
        }
    }

    @Test(arguments: languages)
    func everyKeyIsTranslated(_ code: String) throws {
        let base = try #require(appBundle.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:)))
        let bundle = try #require(appBundle.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)))
        let stringsPath = try #require(base.path(forResource: "Localizable", ofType: "strings"))
        let keys = try #require(NSDictionary(contentsOfFile: stringsPath))
        var missing: [String] = []
        for case let key as String in keys.allKeys {
            let value = bundle.localizedString(forKey: key, value: "\u{0}", table: nil)
            if value == "\u{0}" { missing.append(key) }
        }
        #expect(missing.isEmpty, "\(code) is missing \(missing.count) keys, e.g. \(missing.prefix(5))")
    }
}

