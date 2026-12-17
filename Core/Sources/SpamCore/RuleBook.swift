import Foundation

public enum RuleBookError: Error, Equatable, LocalizedError {
    case overlap
    case limitReached

    public var errorDescription: String? {
        switch self {
        case .overlap: return "Esse número já está em outra regra."
        case .limitReached: return "O limite de \(RuleBook.maxNumbers) números foi atingido."
        }
    }
}

/// Rules sorted by number and free of overlaps. CallKit rejects the whole list when
/// entries are repeated or out of order, so both are guaranteed here.
public struct RuleBook: Equatable, Sendable {
    public struct Rejection: Equatable, Sendable {
        public let rule: SpamRule
        public let reason: RuleBookError
    }

    /// Conservative cap: the extension runs with little memory and Apple does not document the limit.
    public static let maxNumbers = 100_000

    public private(set) var rules: [SpamRule] = []
    public private(set) var numberCount = 0

    public init() {}

    public init(rules: [SpamRule]) throws {
        if let rejection = merge(rules).first { throw rejection.reason }
    }

    public mutating func insert(_ rule: SpamRule) throws {
        if let rejection = merge([rule]).first { throw rejection.reason }
    }

    public mutating func remove(ids: Set<SpamRule.ID>) {
        rules.removeAll { ids.contains($0.id) }
        numberCount = rules.reduce(0) { $0 + $1.numberCount }
    }

    /// Swaps rules for one that covers them, all or nothing: on error the book is unchanged.
    public mutating func replace(ids: Set<SpamRule.ID>, with rule: SpamRule) throws {
        var updated = self
        updated.remove(ids: ids)
        try updated.insert(rule)
        self = updated
    }

    /// Adds every rule that fits and returns the others. Existing rules always win.
    @discardableResult
    public mutating func merge(_ candidates: [SpamRule]) -> [Rejection] {
        let ordered = candidates.enumerated().sorted { lhs, rhs in
            if lhs.element.first != rhs.element.first { return lhs.element.first < rhs.element.first }
            return lhs.offset < rhs.offset
        }
        var accepted: [SpamRule] = []
        var rejected: [Rejection] = []
        var count = numberCount
        for (_, rule) in ordered {
            let overlapsAccepted = accepted.last.map { rule.first <= $0.last } ?? false
            if overlapsAccepted || overlapsExisting(rule) {
                rejected.append(Rejection(rule: rule, reason: .overlap))
            } else if count + rule.numberCount > Self.maxNumbers {
                rejected.append(Rejection(rule: rule, reason: .limitReached))
            } else {
                accepted.append(rule)
                count += rule.numberCount
            }
        }
        if !accepted.isEmpty {
            rules = (rules + accepted).sorted { $0.first < $1.first }
            numberCount = count
        }
        return rejected
    }

    /// The rule that already covers the number, if any.
    public func rule(containing number: PhoneNumber) -> SpamRule? {
        let index = firstRule(endingAtOrAfter: number)
        return index < rules.count && rules[index].first <= number ? rules[index] : nil
    }

    private func overlapsExisting(_ rule: SpamRule) -> Bool {
        let index = firstRule(endingAtOrAfter: rule.first)
        return index < rules.count && rules[index].first <= rule.last
    }

    /// Binary search: index of the first rule whose last number is at or after `number`.
    private func firstRule(endingAtOrAfter number: PhoneNumber) -> Int {
        var low = 0
        var high = rules.count
        while low < high {
            let middle = (low + high) / 2
            if rules[middle].last < number { low = middle + 1 } else { high = middle }
        }
        return low
    }
}
