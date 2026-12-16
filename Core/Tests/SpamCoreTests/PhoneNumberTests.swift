import XCTest
@testable import SpamCore

final class PhoneNumberTests: XCTestCase {
    func testNormalizesBrazilianFormats() throws {
        let cases: [(String, Int64)] = [
            ("(11) 98765-4321", 5_511_987_654_321),
            ("011 98765-4321", 5_511_987_654_321),
            ("+55 11 98765-4321", 5_511_987_654_321),
            ("5511987654321", 5_511_987_654_321),
            ("69 3221-1234", 556_932_211_234),
            // 55 is also the area code of Santa Maria (RS).
            ("55 99999-1234", 5_555_999_991_234),
            ("0800 123 4567", 558_001_234_567),
            ("0303 123 4567", 553_031_234_567),
            ("\u{202A}+55 11 98765\u{2011}4321\u{202C}", 5_511_987_654_321),
        ]
        for (text, expected) in cases {
            XCTAssertEqual(try PhoneNumber(parsing: text).value, expected, text)
        }
    }

    func testAcceptsInternationalNumbersOnlyWithPlus() throws {
        XCTAssertEqual(try PhoneNumber(parsing: "+1 415 555 2671").value, 14_155_552_671)
        XCTAssertThrowsError(try PhoneNumber(parsing: "+0123456789"))
        XCTAssertThrowsError(try PhoneNumber(parsing: "+1234567890123456"))
    }

    func testRejectsInvalidInput() {
        let cases: [(String, PhoneNumberError)] = [
            ("", .empty),
            ("  ", .empty),
            ("+", .empty),
            ("98765-4321", .missingAreaCode),
            ("3221-1234", .missingAreaCode),
            ("11 88765-4321", .invalid),
            ("10 98765-4321", .invalid),
            ("190", .invalid),
            ("11 9876x-4321", .invalidCharacters),
            ("11+987654321", .invalidCharacters),
            ("00 1 415 555 2671", .invalid),
        ]
        for (text, expected) in cases {
            XCTAssertThrowsError(try PhoneNumber(parsing: text), text) { error in
                XCTAssertEqual(error as? PhoneNumberError, expected, text)
            }
        }
    }

    func testFormatsForDisplay() throws {
        XCTAssertEqual(try PhoneNumber(parsing: "11987654321").formatted, "+55 11 98765-4321")
        XCTAssertEqual(try PhoneNumber(parsing: "6932211234").formatted, "+55 69 3221-1234")
        XCTAssertEqual(try PhoneNumber(parsing: "08001234567").formatted, "0800 123 4567")
        XCTAssertEqual(try PhoneNumber(parsing: "+14155552671").formatted, "+14155552671")
    }
}
