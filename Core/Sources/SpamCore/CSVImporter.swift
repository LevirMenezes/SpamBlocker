import Foundation

public enum CSVImportError: Error, Equatable, LocalizedError {
    case fileTooLarge
    case unreadable

    public var errorDescription: String? {
        switch self {
        case .fileTooLarge: return "O arquivo passa de 5 MB."
        case .unreadable: return "Não consegui ler o texto do arquivo."
        }
    }
}

/// Reads `numero;rotulo;acao` lines. Only the number is required; `A..B` means a range
/// and `11 4003*` every number that starts with the prefix.
public enum CSVImporter {
    public struct Row: Equatable, Sendable {
        public let line: Int
        public let rule: SpamRule
    }

    public struct Issue: Equatable, Sendable {
        public let line: Int
        public let message: String

        public init(line: Int, message: String) {
            self.line = line
            self.message = message
        }
    }

    public struct Result: Equatable, Sendable {
        public var rows: [Row] = []
        public var issues: [Issue] = []
    }

    public static let maxBytes = 5 * 1024 * 1024

    public static func parse(_ data: Data) throws -> Result {
        guard data.count <= maxBytes else { throw CSVImportError.fileTooLarge }
        // Excel in Portuguese may save CSV as Windows-1252.
        guard let text = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .windowsCP1252)
                ?? decodeWindows1252(data) else {
            throw CSVImportError.unreadable
        }
        return parse(text)
    }

    /// Bytes 0x80...0x9F of Windows-1252; nil marks the 5 unassigned ones. The rest matches Latin-1.
    private static let windows1252High: [UInt32?] = [
        0x20AC, nil, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
        0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, nil, 0x017D, nil,
        nil, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
        0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, nil, 0x017E, 0x0178,
    ]

    /// Fallback for Foundation builds without Windows-1252 support (Linux, Windows).
    static func decodeWindows1252(_ data: Data) -> String? {
        var scalars = String.UnicodeScalarView()
        for byte in data {
            let code = (0x80...0x9F).contains(byte) ? windows1252High[Int(byte) - 0x80] : UInt32(byte)
            guard let code, let scalar = Unicode.Scalar(code) else { return nil }
            scalars.append(scalar)
        }
        return String(scalars)
    }

    public static func parse(_ text: String) -> Result {
        var result = Result()
        let content = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let lines = content.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
        var sawContent = false
        for (index, line) in lines.enumerated() {
            let fields = splitFields(line)
            guard fields.contains(where: { !$0.isEmpty }) else { continue }
            let isFirst = !sawContent
            sawContent = true
            if isFirst, ["numero", "número", "number"].contains(fields[0].lowercased()) { continue }
            do {
                result.rows.append(Row(line: index + 1, rule: try makeRule(fields)))
            } catch {
                result.issues.append(Issue(line: index + 1, message: error.localizedDescription))
            }
        }
        return result
    }

    private struct UnknownAction: LocalizedError {
        let errorDescription: String? = "Ação desconhecida. Use bloquear ou identificar."
    }

    private static func makeRule(_ fields: [String]) throws -> SpamRule {
        let first: PhoneNumber
        let last: PhoneNumber
        if fields[0].hasSuffix("*") {
            (first, last) = try NumberPrefix.range(parsing: String(fields[0].dropLast()))
        } else {
            let numbers = fields[0].components(separatedBy: "..")
            guard numbers.count <= 2 else { throw PhoneNumberError.invalid }
            first = try PhoneNumber(parsing: numbers[0])
            last = try numbers.count == 2 ? PhoneNumber(parsing: numbers[1]) : first
        }
        let action: SpamRule.Action
        switch fields.count > 2 ? fields[2].lowercased() : "" {
        case "", "bloquear", "block": action = .block
        case "identificar", "identify": action = .identify
        default: throw UnknownAction()
        }
        return try SpamRule(first: first, last: last, label: fields.count > 1 ? fields[1] : "", action: action)
    }

    /// Splits on ";" when the line has one, otherwise on ",". Supports quoted fields.
    static func splitFields(_ line: Substring) -> [String] {
        let separator: Character = line.contains(";") ? ";" : ","
        var fields: [String] = []
        var current = ""
        var quoted = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            let next = line.index(after: index)
            if character == "\"" {
                if quoted, next < line.endIndex, line[next] == "\"" {
                    current.append("\"")
                    index = line.index(after: next)
                    continue
                }
                quoted.toggle()
            } else if character == separator, !quoted {
                fields.append(current)
                current = ""
            } else {
                current.append(character)
            }
            index = next
        }
        fields.append(current)
        return fields.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
