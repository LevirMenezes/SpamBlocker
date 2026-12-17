import Foundation

/// Finds phone numbers in free text: a pasted message, notes, a list copied from somewhere.
/// iOS does not let apps read the system's blocked list or call history, so pasting is the way in.
public enum NumberExtractor {
    public struct Result: Equatable, Sendable {
        /// Unique numbers, in the order they first appear.
        public var numbers: [PhoneNumber] = []
        /// Stretches with enough digits to be a phone number that did not parse (usually missing the area code).
        public var unrecognized: [String] = []

        public init(numbers: [PhoneNumber] = [], unrecognized: [String] = []) {
            self.numbers = numbers
            self.unrecognized = unrecognized
        }
    }

    public static let maxCharacters = 1_000_000
    /// A number is written with at most this many space-separated groups ("+55 11 9 8765 4321").
    static let maxGroups = 6
    static let minimumDigitsToReport = 8

    public static func extract(from text: String) -> Result {
        var result = Result()
        var seen = Set<PhoneNumber>()
        for run in runs(in: text.prefix(maxCharacters)) {
            let groups = run.split(whereSeparator: \.isWhitespace).filter { $0.contains(where: \.isNumber) }
            var pending: [Substring] = []
            var index = 0
            while index < groups.count {
                // Longest match first, so "11 98765 4321" is one number and not three fragments.
                var matched = false
                for end in stride(from: min(groups.count, index + maxGroups), to: index, by: -1) {
                    let candidate = groups[index..<end].joined(separator: " ")
                    guard candidate.filter(\.isNumber).count >= 10,
                          let number = try? PhoneNumber(parsing: candidate) else { continue }
                    report(pending, into: &result)
                    pending = []
                    if seen.insert(number).inserted { result.numbers.append(number) }
                    index = end
                    matched = true
                    break
                }
                if !matched {
                    pending.append(groups[index])
                    index += 1
                }
            }
            report(pending, into: &result)
        }
        return result
    }

    private static func report(_ groups: [Substring], into result: inout Result) {
        let text = groups.joined(separator: " ")
        if text.filter(\.isNumber).count >= minimumDigitsToReport { result.unrecognized.append(text) }
    }

    /// Stretches made only of characters a phone number is written with. Letters, commas,
    /// line breaks, "/" and ":" end a stretch, which keeps dates, times and prices apart.
    static func runs(in text: Substring) -> [Substring] {
        var runs: [Substring] = []
        var start: Substring.Index?
        var index = text.startIndex
        while index < text.endIndex {
            if isPhoneCharacter(text[index]) {
                if start == nil { start = index }
            } else if let runStart = start {
                runs.append(text[runStart..<index])
                start = nil
            }
            index = text.index(after: index)
        }
        if let runStart = start { runs.append(text[runStart...]) }
        return runs
    }

    private static func isPhoneCharacter(_ character: Character) -> Bool {
        switch character {
        case "0"..."9", "+", "(", ")", "-", ".", " ", "\u{00A0}": return true
        default:
            // Dashes and invisible marks that the Phone app and messengers paste along.
            return character.unicodeScalars.allSatisfy {
                $0.properties.generalCategory == .dashPunctuation || $0.properties.generalCategory == .format
            }
        }
    }
}
