import XCTest
@testable import SpamCore

final class RuleBookTests: XCTestCase {
    private let base: Int64 = 551_130_000_000

    private func rule(_ first: Int64, _ last: Int64? = nil, action: SpamRule.Action = .block) throws -> SpamRule {
        try SpamRule(
            first: PhoneNumber(normalized: base + first),
            last: last.map { try PhoneNumber(normalized: base + $0) },
            label: "Teste", action: action)
    }

    func testKeepsRulesSorted() throws {
        let book = try RuleBook(rules: [rule(30), rule(10, 19), rule(20)])
        XCTAssertEqual(book.rules.map { $0.first.value - base }, [10, 20, 30])
        XCTAssertEqual(book.numberCount, 12)
    }

    func testRejectsDuplicatesAndOverlaps() throws {
        var book = try RuleBook(rules: [rule(10, 20)])
        let candidates = try [rule(10), rule(15), rule(20), rule(5, 10), rule(20, 25), rule(0, 30)]
        for overlapping in candidates {
            XCTAssertThrowsError(try book.insert(overlapping)) { XCTAssertEqual($0 as? RuleBookError, .overlap) }
        }
        XCTAssertNoThrow(try book.insert(rule(9)))
        XCTAssertNoThrow(try book.insert(rule(21)))
        XCTAssertEqual(book.rules.count, 3)
    }

    func testMergeKeepsFirstOfRepeatedCandidates() throws {
        var book = RuleBook()
        let kept = try rule(1)
        let repeated = try rule(1, action: .identify)
        let rejected = book.merge([kept, repeated])
        XCTAssertEqual(book.rules, [kept])
        XCTAssertEqual(rejected, [RuleBook.Rejection(rule: repeated, reason: .overlap)])
    }

    func testEnforcesTotalLimit() throws {
        var book = RuleBook()
        for index in 0..<Int64(RuleBook.maxNumbers / SpamRule.maxRange) {
            let start = index * Int64(SpamRule.maxRange)
            try book.insert(rule(start, start + Int64(SpamRule.maxRange) - 1))
        }
        XCTAssertEqual(book.numberCount, RuleBook.maxNumbers)
        XCTAssertThrowsError(try book.insert(rule(9_000_000))) {
            XCTAssertEqual($0 as? RuleBookError, .limitReached)
        }
    }

    func testRemoveUpdatesCount() throws {
        let removed = try rule(1, 5)
        var book = try RuleBook(rules: [removed, rule(9)])
        book.remove(ids: [removed.id])
        XCTAssertEqual(book.numberCount, 1)
    }

    func testRuleValidation() throws {
        XCTAssertThrowsError(try rule(5, 4)) { XCTAssertEqual($0 as? SpamRuleError, .invertedRange) }
        XCTAssertThrowsError(try rule(0, 10_000)) { XCTAssertEqual($0 as? SpamRuleError, .rangeTooLarge) }
        XCTAssertNoThrow(try rule(0, 9_999))
        XCTAssertEqual(SpamRule.sanitize(" Banco\t\n X\u{202E} "), "Banco X")
        XCTAssertEqual(SpamRule.sanitize("  "), "Spam")
        XCTAssertEqual(SpamRule.sanitize(String(repeating: "a", count: 90)).count, SpamRule.maxLabelLength)
    }
}
