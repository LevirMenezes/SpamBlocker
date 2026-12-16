import Foundation

public enum NumberPrefixError: Error, Equatable, LocalizedError {
    case tooShort(minimumDigits: Int)
    case notBrazilian

    public var errorDescription: String? {
        switch self {
        case .tooShort(let minimum):
            return "Prefixo curto demais. Informe pelo menos \(minimum) dígitos (DDD incluso): "
                + "cada prefixo cobre até \(SpamRule.maxRange) números."
        case .notBrazilian:
            return "Prefixo só vale para números do Brasil."
        }
    }
}

/// Turns the start of a Brazilian number ("11 4003", "0303 123") into the range of every
/// number that begins with it. CallKit only takes full numbers, so the range is what iOS gets.
public enum NumberPrefix {
    /// At most 4 free digits keeps the range within `SpamRule.maxRange`.
    static let maxFreeDigits = 4

    public static func range(parsing text: String) throws -> (first: PhoneNumber, last: PhoneNumber) {
        let (digits, hasPlus) = try PhoneNumber.digits(in: text)
        let national: Substring
        if hasPlus {
            guard digits.hasPrefix("55") else { throw NumberPrefixError.notBrazilian }
            national = digits.dropFirst(2)
        } else {
            national = digits.hasPrefix("0") ? digits.dropFirst() : Substring(digits)
        }

        // The third digit says how long the full number is: 9 means mobile (11 digits).
        let length: Int
        if national.count < 3 {
            throw NumberPrefixError.tooShort(minimumDigits: 10 - maxFreeDigits)
        } else if PhoneNumber.nonGeographic.contains(String(national.prefix(3))) {
            length = 10
        } else {
            length = national.dropFirst(2).first == "9" ? 11 : 10
        }
        let free = length - national.count
        guard free >= 0 else { throw PhoneNumberError.invalid }
        guard free <= maxFreeDigits else { throw NumberPrefixError.tooShort(minimumDigits: length - maxFreeDigits) }

        // Trunk "0" in front so that the parser always reads it as a national number.
        let first = try PhoneNumber(parsing: "0" + national + String(repeating: "0", count: free))
        let last = try PhoneNumber(parsing: "0" + national + String(repeating: "9", count: free))
        return (first, last)
    }
}
