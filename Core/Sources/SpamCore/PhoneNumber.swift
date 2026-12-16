import Foundation

public enum PhoneNumberError: Error, Equatable, LocalizedError {
    case empty
    case invalidCharacters
    case missingAreaCode
    case invalid

    public var errorDescription: String? {
        switch self {
        case .empty: return "Informe um número."
        case .invalidCharacters: return "O número tem caracteres inválidos."
        case .missingAreaCode: return "Inclua o DDD."
        case .invalid: return "Número inválido. Use DDD + número, 0800/0303 + 7 dígitos ou + e o código do país."
        }
    }
}

/// A phone number as CallKit expects it: country calling code followed by the national number.
public struct PhoneNumber: Hashable, Comparable, Sendable {
    public let value: Int64

    public static func < (lhs: PhoneNumber, rhs: PhoneNumber) -> Bool { lhs.value < rhs.value }

    /// Accepts an already normalized value. E.164 allows at most 15 digits.
    public init(normalized value: Int64) throws {
        guard (10_000_000...999_999_999_999_999).contains(value) else { throw PhoneNumberError.invalid }
        self.value = value
    }

    /// Parses user input. Numbers without "+" are treated as Brazilian.
    public init(parsing text: String) throws {
        let (digits, hasPlus) = try Self.digits(in: text)

        let normalized: String
        if hasPlus {
            if digits.hasPrefix("55") {
                normalized = try Self.brazilian(String(digits.dropFirst(2)))
            } else {
                guard (8...15).contains(digits.count), !digits.hasPrefix("0") else { throw PhoneNumberError.invalid }
                normalized = digits
            }
        } else if digits.hasPrefix("55"), digits.count == 12 || digits.count == 13 {
            normalized = try Self.brazilian(String(digits.dropFirst(2)))
        } else if digits.hasPrefix("0") {
            normalized = try Self.brazilian(String(digits.dropFirst()))
        } else {
            normalized = try Self.brazilian(digits)
        }
        guard let value = Int64(normalized) else { throw PhoneNumberError.invalid }
        try self.init(normalized: value)
    }

    /// Keeps the digits and drops formatting. Fails on anything that is not part of a phone number.
    static func digits(in text: String) throws -> (digits: String, hasPlus: Bool) {
        var digits = ""
        var hasPlus = false
        for scalar in text.unicodeScalars {
            switch scalar {
            case "0"..."9":
                digits.unicodeScalars.append(scalar)
            case "+" where digits.isEmpty && !hasPlus:
                hasPlus = true
            case "-", "(", ")", ".", "/":
                continue
            default:
                // Copying from the Phone app can bring invisible formatting marks and odd dashes.
                let category = scalar.properties.generalCategory
                guard category == .spaceSeparator || category == .format || category == .dashPunctuation
                        || category == .control else {
                    throw PhoneNumberError.invalidCharacters
                }
            }
        }
        guard !digits.isEmpty else { throw PhoneNumberError.empty }
        return (digits, hasPlus)
    }

    /// Service prefixes (0300, 0303, 0500, 0800, 0900): 10 national digits, no area code.
    static let nonGeographic: Set<String> = ["300", "303", "500", "800", "900"]

    /// Validates a national number (no trunk "0") and returns it prefixed with the country code.
    private static func brazilian(_ national: String) throws -> String {
        let digits = Array(national)
        if digits.count == 8 || digits.count == 9 { throw PhoneNumberError.missingAreaCode }
        guard digits.count == 10 || digits.count == 11 else { throw PhoneNumberError.invalid }

        if digits.count == 10, nonGeographic.contains(String(digits[0..<3])) {
            return "55" + national
        }
        // Area codes never contain 0. Mobile numbers have 9 digits and start with 9.
        guard digits[0] != "0", digits[1] != "0" else { throw PhoneNumberError.invalid }
        if digits.count == 11 {
            guard digits[2] == "9" else { throw PhoneNumberError.invalid }
        } else {
            guard digits[2] >= "2" else { throw PhoneNumberError.invalid }
        }
        return "55" + national
    }

    public var formatted: String {
        let text = String(value)
        guard text.hasPrefix("55"), text.count == 12 || text.count == 13 else { return "+" + text }
        let national = String(text.dropFirst(2))
        if national.count == 10, national.dropFirst().first == "0" {
            return "0\(national.prefix(3)) \(national.dropFirst(3).prefix(3)) \(national.suffix(4))"
        }
        let subscriber = national.dropFirst(2)
        return "+55 \(national.prefix(2)) \(subscriber.dropLast(4))-\(subscriber.suffix(4))"
    }
}

extension PhoneNumber: Codable {
    public init(from decoder: Decoder) throws {
        try self.init(normalized: decoder.singleValueContainer().decode(Int64.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
