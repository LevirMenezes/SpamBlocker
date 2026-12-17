import Foundation

/// Looks for patterns in the rules the person already has. iOS does not tell the app
/// about calls, so the list itself is the only data available.
public enum Patterns {
    /// Spam callers usually rotate through numbers that share everything but the last 4 digits.
    public static let blockSize = Int64(SpamRule.maxRange)
    public static let minimumRules = 3

    public struct Suggestion: Identifiable, Equatable, Sendable {
        public var id: Int64 { first.value }
        public let first: PhoneNumber
        public let last: PhoneNumber
        public let label: String
        /// Blocking rules inside the range, replaced by the single range rule.
        public let replaces: [SpamRule.ID]

        public func makeRule() throws -> SpamRule {
            try SpamRule(first: first, last: last, label: label, action: .block)
        }
    }

    /// Ranges where at least `minimumRules` blocking rules fall, most rules first.
    /// A range is skipped when it holds an "identify" rule or a rule that crosses its edges,
    /// so accepting a suggestion never changes what happens to a number outside of it.
    public static func suggestions(in book: RuleBook) -> [Suggestion] {
        var byBlock: [Int64: [SpamRule]] = [:]
        for rule in book.rules {
            for block in Set([rule.first.value / blockSize, rule.last.value / blockSize]) {
                byBlock[block, default: []].append(rule)
            }
        }
        var result: [Suggestion] = []
        for (block, rules) in byBlock where rules.count >= minimumRules {
            let start = block * blockSize
            let end = start + blockSize - 1
            guard rules.allSatisfy({ $0.action == .block && $0.first.value >= start && $0.last.value <= end }),
                  let first = try? PhoneNumber(normalized: start),
                  let last = try? PhoneNumber(normalized: end) else { continue }
            result.append(Suggestion(
                first: first, last: last, label: mostCommonLabel(rules), replaces: rules.map(\.id)))
        }
        return result.sorted {
            $0.replaces.count != $1.replaces.count ? $0.replaces.count > $1.replaces.count : $0.first < $1.first
        }
    }

    /// Applies every suggestion, all or nothing. Suggestions from one call to `suggestions(in:)`
    /// never share rules, because a rule that touches two blocks keeps both blocks out.
    public static func apply(_ suggestions: [Suggestion], to book: RuleBook) throws -> RuleBook {
        var updated = book
        for suggestion in suggestions {
            try updated.replace(ids: Set(suggestion.replaces), with: suggestion.makeRule())
        }
        return updated
    }

    private static func mostCommonLabel(_ rules: [SpamRule]) -> String {
        var counts: [String: Int] = [:]
        for rule in rules { counts[rule.label, default: 0] += 1 }
        // Ties go to the alphabetically first label, so the result does not depend on hashing.
        return counts.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }?.key ?? SpamRule.defaultLabel
    }

    public struct OriginCount: Identifiable, Equatable, Sendable {
        public var id: String { origin.id }
        public let origin: Origin
        public let rules: Int
    }

    /// How many blocking rules come from each origin, most common first.
    public static func origins(in book: RuleBook) -> [OriginCount] {
        var counts: [Origin: Int] = [:]
        for rule in book.rules where rule.action == .block {
            counts[Origin(rule.first), default: 0] += 1
        }
        return counts.map { OriginCount(origin: $0.key, rules: $0.value) }
            .sorted { $0.rules != $1.rules ? $0.rules > $1.rules : $0.origin.id < $1.origin.id }
    }
}

/// Where a number comes from: a Brazilian area code, a service prefix or another country.
public enum Origin: Hashable, Sendable {
    case areaCode(Int)
    case service(String)
    case international

    public init(_ number: PhoneNumber) {
        let text = String(number.value)
        guard text.hasPrefix("55"), text.count == 12 || text.count == 13 else {
            self = .international
            return
        }
        let national = text.dropFirst(2)
        if text.count == 12, PhoneNumber.nonGeographic.contains(String(national.prefix(3))) {
            self = .service("0" + national.prefix(3))
        } else {
            self = .areaCode(Int(national.prefix(2)) ?? 0)
        }
    }

    public var id: String {
        switch self {
        case .areaCode(let code): return "ddd-\(code)"
        case .service(let prefix): return "svc-\(prefix)"
        case .international: return "intl"
        }
    }

    public var title: String {
        switch self {
        case .areaCode(let code):
            return Self.states[code].map { "DDD \(code) · \($0)" } ?? "DDD \(code)"
        case .service("0303"): return "0303 · Telemarketing"
        case .service("0800"): return "0800 · Gratuito"
        case .service(let prefix): return prefix
        case .international: return "Internacional"
        }
    }

    /// Area codes in use in Brazil (Anatel), by state.
    static let states: [Int: String] = {
        let table: [String: [Int]] = [
            "SP": [11, 12, 13, 14, 15, 16, 17, 18, 19], "RJ": [21, 22, 24], "ES": [27, 28],
            "MG": [31, 32, 33, 34, 35, 37, 38], "PR": [41, 42, 43, 44, 45, 46], "SC": [47, 48, 49],
            "RS": [51, 53, 54, 55], "DF": [61], "GO": [62, 64], "TO": [63], "MT": [65, 66], "MS": [67],
            "AC": [68], "RO": [69], "BA": [71, 73, 74, 75, 77], "SE": [79], "PE": [81, 87], "AL": [82],
            "PB": [83], "RN": [84], "CE": [85, 88], "PI": [86, 89], "PA": [91, 93, 94], "AM": [92, 97],
            "RR": [95], "AP": [96], "MA": [98, 99],
        ]
        var result: [Int: String] = [:]
        for (state, codes) in table { for code in codes { result[code] = state } }
        return result
    }()
}
