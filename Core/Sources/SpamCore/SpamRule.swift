import Foundation

public enum SpamRuleError: Error, Equatable, LocalizedError {
    case invertedRange
    case rangeTooLarge

    public var errorDescription: String? {
        switch self {
        case .invertedRange: return "O fim da faixa vem antes do início."
        case .rangeTooLarge: return "A faixa passa de \(SpamRule.maxRange) números."
        }
    }
}

/// One number, or a small contiguous range, to block or to label.
public struct SpamRule: Identifiable, Hashable, Codable, Sendable {
    public enum Action: String, Codable, CaseIterable, Sendable {
        case block
        case identify
    }

    public static let maxRange = 10_000
    public static let maxLabelLength = 40
    public static let defaultLabel = "Spam"

    public let id: UUID
    public let first: PhoneNumber
    public let last: PhoneNumber
    public let label: String
    public let action: Action

    public init(id: UUID = UUID(), first: PhoneNumber, last: PhoneNumber? = nil, label: String, action: Action) throws {
        let last = last ?? first
        guard first <= last else { throw SpamRuleError.invertedRange }
        guard last.value - first.value < Int64(Self.maxRange) else { throw SpamRuleError.rangeTooLarge }
        self.id = id
        self.first = first
        self.last = last
        self.label = Self.sanitize(label)
        self.action = action
    }

    private enum CodingKeys: String, CodingKey {
        case id, first, last, label, action
    }

    // Goes through the validating initializer, so a tampered file cannot create an invalid range.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: container.decode(UUID.self, forKey: .id),
            first: container.decode(PhoneNumber.self, forKey: .first),
            last: container.decode(PhoneNumber.self, forKey: .last),
            label: container.decode(String.self, forKey: .label),
            action: container.decode(Action.self, forKey: .action)
        )
    }

    public var isRange: Bool { first != last }
    public var numberCount: Int { Int(last.value - first.value) + 1 }

    /// Control characters would break the directory file, and formatting marks can disguise the label.
    static func sanitize(_ label: String) -> String {
        let visible = label.unicodeScalars.map { scalar -> Character in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: return " "
            default: return Character(scalar)
            }
        }
        let collapsed = String(visible).split(separator: " ").joined(separator: " ")
        let trimmed = String(collapsed.prefix(maxLabelLength)).trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? defaultLabel : trimmed
    }
}
