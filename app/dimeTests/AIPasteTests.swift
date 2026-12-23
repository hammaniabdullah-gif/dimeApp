//
//  AIPasteTests.swift
//  dimeTests
//

@testable import dime
import XCTest

final class AIPasteTests: XCTestCase {
    private let header = "Date,Note,Amount,Category,Type,Currency"

    private func read(_ text: String, known: Set<String> = ["Food", "Transport"]) throws -> (result: ImportParseResult, landing: AIPaste.Landing) {
        let table = try XCTUnwrap(CSVTable.parse(XCTUnwrap(AIPaste.csv(from: text))))
        let mapping = ColumnMapping.detect(in: table)
        let formats = AIPaste.dateFormats(for: table.column(try XCTUnwrap(mapping[.date])))
        let result = ImportParseResult.build(table: table, mapping: mapping, dateFormat: formats.first ?? "")
        let landing = AIPaste.landing(table: table, mapping: mapping, dateFormats: formats, result: result) { known.contains($0.name) }
        return (result, landing)
    }

    func testPlainListGoesToReview() throws {
        let (result, landing) = try read("""
        \(header)
        2026-12-23 13:10,Lunch,850,Food,Expense,DZD
        2026-12-23 18:00,Taxi,400,Transport,Expense,DZD
        """)

        XCTAssertEqual(landing, .review)
        XCTAssertEqual(result.rows.map(\.amount), [850, 400])
        XCTAssertEqual(result.rows.map(\.note), ["Lunch", "Taxi"])
        XCTAssertEqual(result.rows.map(\.currencyCode), ["DZD", "DZD"])
        XCTAssertEqual(result.rows.map(\.income), [false, false])
        XCTAssertEqual(result.skippedCount, 0)
    }

    func testFenceAndSentencesAreRemoved() throws {
        let (result, landing) = try read("""
        Sure, here are your expenses:

        ```csv
        \(header)
        2026-12-23 13:10,Lunch,850,Food,Expense,DZD
        ```

        That's 1 expense, 850 in total. Anything else?
        """)

        XCTAssertEqual(landing, .review)
        XCTAssertEqual(result.rows.map(\.amount), [850])
        XCTAssertEqual(result.skippedCount, 0)
    }

    func testSentencesWithoutAFenceAreRemoved() throws {
        let (result, landing) = try read("""
        Here you go, as asked:
        \(header)
        2026-12-23 13:10,Lunch,850,Food,Expense,DZD

        Let me know, happy to help!
        """)

        XCTAssertEqual(landing, .review)
        XCTAssertEqual(result.rows.count, 1)
        XCTAssertEqual(result.skippedCount, 0)
    }

    func testUnknownCategoryAsksFirst() throws {
        let (result, landing) = try read("""
        \(header)
        2026-12-23 13:10,Lunch,850,Food,Expense,DZD
        2026-12-23 15:00,Vet,3000,Pets,Expense,DZD
        """)

        XCTAssertEqual(landing, .categories)
        XCTAssertEqual(result.rows.count, 2)
    }

    func testBadDateIsSkippedWithItsReason() throws {
        let (result, landing) = try read("""
        \(header)
        2026-12-23 13:10,Lunch,850,Food,Expense,DZD
        yesterday,Taxi,400,Transport,Expense,DZD
        """)

        XCTAssertEqual(landing, .review)
        XCTAssertEqual(result.rows.map(\.note), ["Lunch"])
        XCTAssertEqual(result.skippedRows, [SkippedImportRow(text: "yesterday, Taxi, 400, Transport, Expense, DZD", reason: .date)])
    }

    func testCommaInsideAQuotedNote() throws {
        let (result, landing) = try read("""
        \(header)
        2026-12-23 13:10,"Lunch, with Ali",850,Food,Expense,DZD
        """)

        XCTAssertEqual(landing, .review)
        XCTAssertEqual(result.rows.map(\.note), ["Lunch, with Ali"])
        XCTAssertEqual(result.rows.map(\.amount), [850])
    }

    func testDayAndMonthThatCouldBeSwappedAreAskedAbout() throws {
        let (_, landing) = try read("""
        \(header)
        03/04/2026,Lunch,850,Food,Expense,DZD
        """)

        XCTAssertEqual(landing, .columns)
    }

    func testTextWithoutAListIsRefused() {
        XCTAssertNil(AIPaste.csv(from: "Hello, how can I help you today?"))
        XCTAssertNil(AIPaste.csv(from: ""))
    }
}
