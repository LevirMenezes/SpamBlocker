import Foundation

/// Persists the rules for the app (JSON) and for the extension (directory file).
public struct RuleStorage: Sendable {
    private struct Payload: Codable {
        var version = 1
        var rules: [SpamRule]
    }

    public static let directoryFileName = "directory.txt"

    private let folder: URL
    private var rulesURL: URL { folder.appendingPathComponent("rules.json") }
    private var directoryURL: URL { folder.appendingPathComponent(Self.directoryFileName) }

    public init(folder: URL) {
        self.folder = folder
    }

    public func load() throws -> RuleBook {
        guard FileManager.default.fileExists(atPath: rulesURL.path) else { return RuleBook() }
        let payload = try JSONDecoder().decode(Payload.self, from: Data(contentsOf: rulesURL))
        return try RuleBook(rules: payload.rules)
    }

    public func save(_ book: RuleBook) throws {
        let json = try JSONEncoder().encode(Payload(rules: book.rules))
        try json.write(to: rulesURL, options: Self.writeOptions)
        try DirectoryFile.encode(book).write(to: directoryURL, options: Self.writeOptions)
    }

    /// Keeps an unreadable file for diagnosis instead of overwriting the user's rules.
    @discardableResult
    public func setAsideUnreadableRules() throws -> URL {
        let backup = folder.appendingPathComponent("rules-unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try FileManager.default.moveItem(at: rulesURL, to: backup)
        return backup
    }

    private static var writeOptions: Data.WritingOptions {
        #if os(iOS)
        // The system may reload the extension while the phone is locked.
        return [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        return [.atomic]
        #endif
    }
}
