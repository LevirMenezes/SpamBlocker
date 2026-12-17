import XCTest
@testable import SpamCore

final class ExtractorTests: XCTestCase {
    private func values(_ text: String) -> [Int64] {
        NumberExtractor.extract(from: text).numbers.map(\.value)
    }

    func testFindsNumbersWrittenInDifferentWays() {
        let text = """
        Me ligaram do (11) 98765-4321 e depois do 11 4003-1234.
        +55 21 3333 4444, 0800 123 4567; 011987654322
        Outro: +1 415 555 0100
        """
        XCTAssertEqual(values(text), [
            5_511_987_654_321, 551_140_031_234, 552_133_334_444, 558_001_234_567, 5_511_987_654_322, 14_155_550_100,
        ])
    }

    func testSplitsNumbersSeparatedOnlyBySpaces() {
        XCTAssertEqual(values("11 98765-4321 11 91234-5678"), [5_511_987_654_321, 5_511_912_345_678])
    }

    func testIgnoresDatesTimesAndPrices() {
        XCTAssertEqual(values("Em 17/12/2026 às 10:30, cobrança de R$ 1.234,56. Protocolo 2026"), [])
    }

    func testRemovesRepeatedNumbers() {
        XCTAssertEqual(values("11 98765-4321\n(11) 98765-4321\n+55 11 98765 4321"), [5_511_987_654_321])
    }

    func testReportsNumbersItCouldNotRead() {
        let result = NumberExtractor.extract(from: "98765-4321 e 11 98765-4321 e 123")
        XCTAssertEqual(result.numbers.map(\.value), [5_511_987_654_321])
        XCTAssertEqual(result.unrecognized, ["98765-4321"])
    }

    func testDoesNotGlueATrailingNumberOntoAPhone() {
        // Greedy matching must stop at the longest valid number, not swallow the year.
        XCTAssertEqual(values("11 98765-4321 2026"), [5_511_987_654_321])
    }

    func testAcceptsPastedFormattingMarks() {
        XCTAssertEqual(values("\u{202A}+55\u{00A0}11\u{00A0}98765\u{2011}4321\u{202C}"), [5_511_987_654_321])
    }

    func testEmptyText() {
        XCTAssertEqual(NumberExtractor.extract(from: ""), NumberExtractor.Result())
    }

    // MARK: RuleBook lookup

    func testFindsTheRuleThatCoversANumber() throws {
        let range = try SpamRule(first: PhoneNumber(normalized: 551_140_030_000),
                                 last: PhoneNumber(normalized: 551_140_039_999), label: "Central", action: .block)
        let single = try SpamRule(first: PhoneNumber(normalized: 5_511_987_654_321), label: "X", action: .identify)
        let book = try RuleBook(rules: [range, single])
        XCTAssertEqual(book.rule(containing: try PhoneNumber(normalized: 551_140_035_555)), range)
        XCTAssertEqual(book.rule(containing: try PhoneNumber(normalized: 5_511_987_654_321)), single)
        XCTAssertNil(book.rule(containing: try PhoneNumber(normalized: 551_140_040_000)))
        XCTAssertNil(RuleBook().rule(containing: try PhoneNumber(normalized: 551_140_040_000)))
    }
}
