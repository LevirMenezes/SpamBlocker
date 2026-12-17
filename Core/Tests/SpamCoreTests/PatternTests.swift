import XCTest
@testable import SpamCore

final class PatternTests: XCTestCase {
    // MARK: Prefix

    func testPrefixCoversEveryNumberThatStartsWithIt() throws {
        let cases: [(String, Int64, Int64)] = [
            ("11 4003", 551_140_030_000, 551_140_039_999),
            ("(11) 4003-12", 551_140_031_200, 551_140_031_299),
            ("011 98765", 5_511_987_650_000, 5_511_987_659_999),
            ("+55 11 98765-4", 5_511_987_654_000, 5_511_987_654_999),
            ("0303 123", 553_031_230_000, 553_031_239_999),
            ("0800 123 4567", 558_001_234_567, 558_001_234_567),
        ]
        for (text, first, last) in cases {
            let range = try NumberPrefix.range(parsing: text)
            XCTAssertEqual(range.first.value, first, text)
            XCTAssertEqual(range.last.value, last, text)
        }
    }

    func testPrefixRejectsWhatCannotBecomeARange() {
        let cases: [(String, Error)] = [
            ("11", NumberPrefixError.tooShort(minimumDigits: 6)),
            ("11 400", NumberPrefixError.tooShort(minimumDigits: 6)),
            ("11 9876", NumberPrefixError.tooShort(minimumDigits: 7)),
            ("0303", NumberPrefixError.tooShort(minimumDigits: 6)),
            ("+1 415 555", NumberPrefixError.notBrazilian),
            ("11 98765 43210", PhoneNumberError.invalid),
            ("11 1234", PhoneNumberError.invalid),
            ("", PhoneNumberError.empty),
        ]
        for (text, expected) in cases {
            XCTAssertThrowsError(try NumberPrefix.range(parsing: text), text) {
                XCTAssertEqual($0.localizedDescription, expected.localizedDescription, text)
            }
        }
    }

    func testCSVAcceptsPrefixes() {
        let result = CSVImporter.parse("11 4003*;Central;bloquear\n11*;Tudo\n")
        XCTAssertEqual(result.rows.map(\.rule.numberCount), [10_000])
        XCTAssertEqual(result.rows.first?.rule.first.value, 551_140_030_000)
        XCTAssertEqual(result.issues.map(\.line), [2])
    }

    // MARK: Suggestions

    private func rule(_ value: Int64, _ last: Int64? = nil, _ label: String = "Spam",
                      action: SpamRule.Action = .block) throws -> SpamRule {
        try SpamRule(first: PhoneNumber(normalized: value),
                     last: last.map { try PhoneNumber(normalized: $0) }, label: label, action: action)
    }

    func testSuggestsTheBlockSharedByThreeRules() throws {
        let book = try RuleBook(rules: [
            rule(551_140_030_001, nil, "Banco"), rule(551_140_035_000, 551_140_035_009, "Banco"),
            rule(551_140_039_999, nil, "Outro"),
            rule(551_140_040_001), rule(551_140_040_002),  // only two in this block
        ])
        let suggestions = Patterns.suggestions(in: book)
        XCTAssertEqual(suggestions.count, 1)
        let suggestion = try XCTUnwrap(suggestions.first)
        XCTAssertEqual(suggestion.first.value, 551_140_030_000)
        XCTAssertEqual(suggestion.last.value, 551_140_039_999)
        XCTAssertEqual(suggestion.label, "Banco")
        XCTAssertEqual(suggestion.replaces.count, 3)

        var applied = book
        try applied.replace(ids: Set(suggestion.replaces), with: suggestion.makeRule())
        XCTAssertEqual(applied.rules.count, 3)
        XCTAssertEqual(applied.numberCount, 10_000 + 2)
        XCTAssertTrue(Patterns.suggestions(in: applied).isEmpty)
    }

    func testSkipsBlocksWithIdentifyOrCrossingRules() throws {
        let withIdentify = try RuleBook(rules: [
            rule(551_140_030_001), rule(551_140_030_002), rule(551_140_030_003),
            rule(551_140_030_004, action: .identify),
        ])
        XCTAssertTrue(Patterns.suggestions(in: withIdentify).isEmpty)

        let crossing = try RuleBook(rules: [
            rule(551_140_030_001), rule(551_140_030_002), rule(551_140_039_998, 551_140_040_005),
        ])
        XCTAssertTrue(Patterns.suggestions(in: crossing).isEmpty)
    }

    func testReplaceLeavesTheBookUntouchedOnError() throws {
        let kept = try rule(551_140_030_001)
        var book = try RuleBook(rules: [kept, rule(551_140_030_500)])
        let original = book
        XCTAssertThrowsError(try book.replace(ids: [kept.id], with: rule(551_140_030_000, 551_140_030_999)))
        XCTAssertEqual(book, original)
    }

    func testAppliesEverySuggestionAtOnce() throws {
        let book = try RuleBook(rules: [
            rule(551_140_030_001), rule(551_140_030_002), rule(551_140_030_003),
            rule(5_511_987_650_001), rule(5_511_987_650_002), rule(5_511_987_650_003),
            rule(552_133_334_444),
        ])
        let suggestions = Patterns.suggestions(in: book)
        XCTAssertEqual(suggestions.count, 2)

        let applied = try Patterns.apply(suggestions, to: book)
        XCTAssertEqual(applied.rules.count, 3)
        XCTAssertEqual(applied.numberCount, 20_001)
        XCTAssertTrue(Patterns.suggestions(in: applied).isEmpty)
    }

    func testApplyingAllIsAllOrNothing() throws {
        let book = try RuleBook(rules: [
            rule(551_140_030_001), rule(551_140_030_002), rule(551_140_030_003),
        ])
        let stale = Patterns.suggestions(in: book)
        // The list changed after the suggestion was made: a new rule now sits in the block.
        var changed = book
        try changed.insert(rule(551_140_030_500))
        XCTAssertThrowsError(try Patterns.apply(stale, to: changed))
    }

    func testLabelTiesAreDeterministic() throws {
        let book = try RuleBook(rules: [
            rule(551_140_030_001, nil, "B"), rule(551_140_030_002, nil, "A"), rule(551_140_030_003, nil, "C"),
        ])
        XCTAssertEqual(Patterns.suggestions(in: book).first?.label, "A")
    }

    // MARK: Origins

    func testGroupsBlockedRulesByOrigin() throws {
        let book = try RuleBook(rules: [
            rule(5_511_987_654_321), rule(551_140_030_000), rule(556_932_211_234),
            rule(553_031_234_567), rule(14_155_552_671),
            rule(5_521_987_654_321, action: .identify),
        ])
        let origins = Patterns.origins(in: book)
        XCTAssertEqual(origins.first, Patterns.OriginCount(origin: .areaCode(11), rules: 2))
        XCTAssertEqual(Set(origins.map(\.origin.title)),
                       ["DDD 11 · SP", "DDD 69 · RO", "0303 · Telemarketing", "Internacional"])
    }

    func testEveryAreaCodeHasAState() {
        XCTAssertEqual(Origin.states.count, 67)
        XCTAssertNil(Origin.states[20])
        XCTAssertEqual(Origin.areaCode(55).title, "DDD 55 · RS")
    }
}
