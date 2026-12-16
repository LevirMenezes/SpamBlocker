import Foundation

public enum DirectoryFileError: Error, Equatable {
    case unsupportedVersion
    case malformed(line: Int)
    case outOfOrder(line: Int)
}

/// Compact file the app writes and the extension reads, one rule per line in ascending order.
/// It is scanned line by line, because the extension cannot afford decoding the full JSON.
public enum DirectoryFile {
    static let header = "SPAMDIR1"

    public static func encode(_ book: RuleBook) -> Data {
        var text = header + "\n"
        for rule in book.rules {
            let kind = rule.action == .block ? "B" : "I"
            text += "\(kind)\t\(rule.first.value)\t\(rule.last.value)\t\(rule.label)\n"
        }
        return Data(text.utf8)
    }

    /// Calls `body` with (first, last, label) for each rule with the given action.
    public static func forEach(
        _ action: SpamRule.Action,
        in data: Data,
        _ body: (Int64, Int64, String) throws -> Void
    ) throws {
        let wanted = action == .block ? "B" : "I"
        var cursor = data.startIndex
        var lineNumber = 0
        var previous: Int64 = 0
        while cursor < data.endIndex {
            let end = data[cursor...].firstIndex(of: 0x0A) ?? data.endIndex
            let line = String(decoding: data[cursor..<end], as: UTF8.self)
            cursor = end < data.endIndex ? data.index(after: end) : end
            lineNumber += 1
            if lineNumber == 1 {
                guard line == header else { throw DirectoryFileError.unsupportedVersion }
                continue
            }
            let fields = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false)
            guard fields.count == 4, fields[0] == "B" || fields[0] == "I",
                  let first = Int64(fields[1]), let last = Int64(fields[2]),
                  first > 0, first <= last, last - first < Int64(SpamRule.maxRange) else {
                throw DirectoryFileError.malformed(line: lineNumber)
            }
            guard first > previous else { throw DirectoryFileError.outOfOrder(line: lineNumber) }
            previous = last
            if fields[0] == wanted { try body(first, last, String(fields[3])) }
        }
        guard lineNumber > 0 else { throw DirectoryFileError.unsupportedVersion }
    }
}
