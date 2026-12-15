import Testing
@testable import FTCore

@Suite struct LanguageCatalogTests {
    let catalog = LanguageCatalog.planned

    @Test func hasFiftyNineLanguagesWithChineseSplitInTwo() {
        #expect(catalog.entries.count == 60)
        #expect(Set(catalog.languages).count == 60)
    }

    @Test func appleCoversTwentyCodes() {
        #expect(catalog.entries.filter(\.plannedApple).count == 20)
    }

    @Test func everyLanguageHasMLKitCoverage() {
        #expect(catalog.entries.allSatisfy { $0.plannedMLKit })
    }

    @Test func chineseMapsToSingleMLKitCode() {
        #expect(Language("zh-Hans").mlKitCode == "zh")
        #expect(Language("zh-Hant").mlKitCode == "zh")
        #expect(Language("ko").mlKitCode == "ko")
    }

    @Test func rightToLeftLanguagesAreMarked() {
        let rtl = catalog.entries.filter(\.isRightToLeft).map(\.language.code)
        #expect(Set(rtl) == ["ar", "he", "fa", "ur"])
    }

    @Test func swappedPairReversesDirection() {
        let pair = LanguagePair(source: .korean, target: .english)
        #expect(pair.swapped == LanguagePair(source: .english, target: .korean))
    }
}

@Suite struct ResultMergerTests {
    @Test func identicalResultsMerge() {
        let merged = ResultMerger.merge([
            (.appleHighFidelity, "Where is the station?"),
            (.appleStandard, "where is the station"),
            (.mlKit, "Where's the station?"),
        ])
        #expect(merged.count == 2)
        #expect(merged[0].text == "Where is the station?")
        #expect(merged[0].engines == [.appleHighFidelity, .appleStandard])
        #expect(merged[1].engines == [.mlKit])
    }

    @Test func whitespaceDifferencesMerge() {
        let merged = ResultMerger.merge([
            (.appleStandard, "역이  어디에\n있나요?"),
            (.mlKit, "역이 어디에 있나요"),
        ])
        #expect(merged.count == 1)
    }

    @Test func emptyResultsAreDropped() {
        let merged = ResultMerger.merge([(.mlKit, "  "), (.appleStandard, "Hi")])
        #expect(merged.map(\.text) == ["Hi"])
    }

    @Test func cjkPunctuationIsIgnoredAtEnd() {
        let merged = ResultMerger.merge([
            (.appleStandard, "トイレはどこですか？"),
            (.mlKit, "トイレはどこですか"),
        ])
        #expect(merged.count == 1)
    }
}
