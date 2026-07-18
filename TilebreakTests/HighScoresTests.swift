import XCTest
@testable import Tilebreak

/// Covers the high-score ledger, including the date carried alongside
/// each record that the end-of-game screen surfaces.
@MainActor
final class HighScoresTests: XCTestCase {

    private func entry(score: Int,
                       layout: Layout.ID = .garden,
                       seconds: Double = 300,
                       combo: Int = 4,
                       date: Date? = Date()) -> HighScoreEntry {
        HighScoreEntry(layoutId: layout, score: score, elapsedSeconds: seconds,
                       bestCombo: combo, matches: 72, date: date)
    }

    func test_bestEntry_returnsTopScoreWithItsDate() {
        let older = Date(timeIntervalSince1970: 1_700_000_000)
        var list = HighScoreList()
        _ = list.insert(entry(score: 5_000, date: older))
        _ = list.insert(entry(score: 9_000, date: older.addingTimeInterval(86_400)))
        _ = list.insert(entry(score: 1_000, date: older))

        let best = list.bestEntry(for: .garden)
        XCTAssertEqual(best?.score, 9_000)
        XCTAssertEqual(best?.date, older.addingTimeInterval(86_400))
        XCTAssertNotNil(best?.formattedDate)
    }

    func test_bestTimeAndComboAreRankedIndependentlyOfScore() {
        var list = HighScoreList()
        _ = list.insert(entry(score: 9_000, seconds: 600, combo: 3))
        _ = list.insert(entry(score: 2_000, seconds: 120, combo: 11))

        XCTAssertEqual(list.bestEntry(for: .garden)?.score, 9_000)
        XCTAssertEqual(list.bestTimeEntry(for: .garden)?.elapsedSeconds, 120,
                       "Fastest clear is not necessarily the highest-scoring one")
        XCTAssertEqual(list.bestComboEntry(for: .garden)?.bestCombo, 11)
    }

    func test_scoresAreSeparatedByLayout() {
        var list = HighScoreList()
        _ = list.insert(entry(score: 9_000, layout: .garden))
        _ = list.insert(entry(score: 1_000, layout: .turtle))

        XCTAssertEqual(list.bestEntry(for: .garden)?.score, 9_000)
        XCTAssertEqual(list.bestEntry(for: .turtle)?.score, 1_000)
        XCTAssertNil(list.bestEntry(for: .cross))
    }

    // MARK: - Decode resilience

    /// A record written without a date must still load, and must report
    /// its date honestly as unknown rather than being backfilled.
    func test_recordWithoutDate_decodesAndReportsPreviously() throws {
        let json = """
        {
          "id": "9F1D2C3B-0000-4000-8000-000000000001",
          "layoutId": "garden",
          "score": 4321,
          "elapsedSeconds": 250.5,
          "bestCombo": 6,
          "matches": 72
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(HighScoreEntry.self, from: json)

        XCTAssertEqual(decoded.score, 4321)
        XCTAssertNil(decoded.date, "Missing date must stay nil, never fabricated")
        XCTAssertNil(decoded.formattedDate)
        XCTAssertEqual(decoded.whenDescription, "previously")
    }

    func test_datedRecord_roundTripsAndFormats() throws {
        let original = entry(score: 777, date: Date(timeIntervalSince1970: 1_750_000_000))
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HighScoreEntry.self, from: data)

        XCTAssertEqual(decoded.date, original.date)
        XCTAssertNotNil(decoded.formattedDate)
        XCTAssertNotEqual(decoded.whenDescription, "previously")
    }

    /// A whole ledger written by an older build must survive a round trip.
    ///
    /// Note the shape: `byLayout` is keyed by `Layout.ID`, a String-raw
    /// enum, and Swift does *not* give such keys `CodingKeyRepresentable`
    /// automatically — so the dictionary encodes as a flat alternating
    /// [key, value, key, value] JSON array, not an object. This fixture
    /// mirrors what the app actually writes to disk.
    func test_legacyLedgerJSON_decodesWithoutLosingScores() throws {
        let json = """
        {
          "byLayout": [
            "garden",
            [
              {
                "id": "9F1D2C3B-0000-4000-8000-000000000002",
                "layoutId": "garden",
                "score": 8888,
                "elapsedSeconds": 400,
                "bestCombo": 7,
                "matches": 72
              }
            ]
          ]
        }
        """.data(using: .utf8)!

        let list = try JSONDecoder().decode(HighScoreList.self, from: json)
        XCTAssertEqual(list.bestEntry(for: .garden)?.score, 8888)
        XCTAssertEqual(list.bestEntry(for: .garden)?.whenDescription, "previously")
    }

    func test_ledgerKeepsOnlyTopTenPerLayout() {
        var list = HighScoreList()
        for i in 1...15 { _ = list.insert(entry(score: i * 100)) }

        let entries = list.entries(for: .garden)
        XCTAssertEqual(entries.count, HighScoreList.maxPerLayout)
        XCTAssertEqual(entries.first?.score, 1_500)
        XCTAssertEqual(entries.last?.score, 600, "Lowest six fell off the table")
    }
}
