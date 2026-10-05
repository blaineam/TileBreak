import XCTest
@testable import Tilebreak

/// Every name the game shows for a layout, theme, face set, rule set,
/// mode or achievement must be translated into each shipped language.
/// Complements `levi audit Tilebreak --deep`, which checks the catalog
/// as a whole; this pins the in-game catalogs to it, so adding a layout
/// or achievement without translations fails here.
@MainActor
final class LocalizationCatalogTests: XCTestCase {

    private static let languages = ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"]

    private func loadCatalog(file: StaticString = #filePath) throws -> [String: Any] {
        let url = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Tilebreak/Resources/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(json["strings"] as? [String: Any])
    }

    /// The English source strings the game catalogs produce. Read while
    /// the test host runs in English, so each is its own catalog key.
    private func displayedStrings() -> [String] {
        var out: [String] = []
        out += LayoutCatalog.allLayouts.map(\.displayName)
        out.append(LayoutCatalog.displayName(for: .random))
        out += ThemeCatalog.all.map(\.displayName)
        out += TileFaceCatalog.all.flatMap { [$0.displayName, $0.subtitle] }
        out += MatchRules.allCases.flatMap { [$0.displayName, $0.subtitle] }
        out += GameMode.allCases.flatMap { [$0.displayName, $0.subtitle] }
        out += AchievementCatalog.all.flatMap { [$0.title, $0.detail] }
        return out
    }

    func test_everyCatalogNameIsTranslatedInEveryShippedLanguage() throws {
        try XCTSkipUnless(Bundle.main.preferredLocalizations.first == "en",
                          "needs the test host in English to read source keys")
        let strings = try loadCatalog()
        let names = displayedStrings()
        XCTAssertGreaterThan(names.count, 60)

        var missing: [String] = []
        for name in Set(names).sorted() {
            guard let entry = strings[name] as? [String: Any] else {
                missing.append("'\(name)' is not in Localizable.xcstrings")
                continue
            }
            let locs = entry["localizations"] as? [String: Any] ?? [:]
            for lang in Self.languages {
                let unit = (locs[lang] as? [String: Any])?["stringUnit"] as? [String: Any]
                let value = unit?["value"] as? String ?? ""
                let state = unit?["state"] as? String ?? "missing"
                if value.isEmpty || state != "translated" {
                    missing.append("'\(name)' [\(lang)]: \(state)")
                }
            }
        }
        XCTAssertTrue(missing.isEmpty, missing.joined(separator: "\n"))
    }

    /// The shipped bundle really resolves a translation at runtime — the
    /// catalog isn't just present in source.
    func test_theBundleResolvesTranslationsAtRuntime() throws {
        for lang in Self.languages {
            let path = try XCTUnwrap(Bundle.main.path(forResource: lang, ofType: "lproj"),
                                     "\(lang).lproj missing from the app bundle")
            let bundle = try XCTUnwrap(Bundle(path: path))
            let translated = bundle.localizedString(forKey: "Garden", value: "∅", table: nil)
            XCTAssertNotEqual(translated, "∅", lang)
            XCTAssertFalse(translated.isEmpty, lang)
            XCTAssertNotEqual(translated, "Garden", lang)
        }
    }
}
