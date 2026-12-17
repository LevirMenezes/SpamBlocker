import Combine
import Foundation
import OSLog
import SpamCore

@MainActor
final class RuleStore: ObservableObject {
    enum SyncState: Equatable {
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    struct ImportReport: Identifiable {
        let id = UUID()
        let imported: Int
        let issues: [String]
        /// Blocks that only became suggestions because of this import.
        let newSuggestions: [Patterns.Suggestion]
    }

    @Published private(set) var book = RuleBook() {
        didSet { suggestions = Patterns.suggestions(in: book) }
    }
    /// Recomputed on every change, so the Patterns tab can show a badge without asking.
    @Published private(set) var suggestions: [Patterns.Suggestion] = []
    @Published private(set) var syncState: SyncState = .idle
    /// nil while unknown.
    @Published private(set) var isExtensionEnabled: Bool?
    @Published var errorMessage: String?
    @Published var importReport: ImportReport?

    /// False when the signature dropped the App Group: the extension cannot see the rules.
    let hasSharedFolder: Bool

    private let storage: RuleStorage
    private let client = CallDirectoryClient()
    private let logger = Logger(subsystem: "SpamBlocker.App", category: "rules")
    private var needsAnotherSync = false
    private var canSave = true

    init() {
        let shared = AppGroup.containerURL()
        hasSharedFolder = shared != nil
        storage = RuleStorage(folder: shared ?? URL.documentsDirectory)
        do {
            book = try storage.load()
        } catch {
            logger.error("Could not read the rules: \(String(describing: error), privacy: .public)")
            do {
                try storage.setAsideUnreadableRules()
                errorMessage = "Não consegui ler a lista salva. Guardei uma cópia do arquivo e comecei uma lista vazia."
            } catch {
                // Saving now would overwrite rules that may still be recoverable.
                canSave = false
                errorMessage = "Não consegui ler a lista salva. Feche e abra o app antes de mudar algo."
            }
        }
        // didSet does not run inside init.
        suggestions = Patterns.suggestions(in: book)
    }

    func add(_ rule: SpamRule) throws {
        var updated = book
        try updated.insert(rule)
        try commit(updated)
    }

    /// Swaps the rules inside each suggested range for one rule that blocks the whole range.
    /// All or nothing: if one suggestion no longer fits, the list stays as it was.
    func apply(_ suggestions: [Patterns.Suggestion]) {
        do {
            try commit(Patterns.apply(suggestions, to: book))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Adds numbers found in pasted text, one rule each.
    func importNumbers(_ numbers: [PhoneNumber], label: String, action: SpamRule.Action) {
        do {
            let rules = try numbers.map { try SpamRule(first: $0, label: label, action: action) }
            var updated = book
            let rejections = updated.merge(rules)
            try finishImport(updated, imported: rules.count - rejections.count,
                             issues: rejections.map { "\($0.rule.first.formatted): \($0.reason.localizedDescription)" })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(ids: Set<SpamRule.ID>) {
        var updated = book
        updated.remove(ids: ids)
        do {
            try commit(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importCSV(from url: URL) async {
        do {
            let parsed = try await Task.detached(priority: .userInitiated) { () throws -> CSVImporter.Result in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= CSVImporter.maxBytes else { throw CSVImportError.fileTooLarge }
                return try CSVImporter.parse(Data(contentsOf: url))
            }.value

            var updated = book
            let rejections = updated.merge(parsed.rows.map(\.rule))

            let lines = Dictionary(uniqueKeysWithValues: parsed.rows.map { ($0.rule.id, $0.line) })
            let conflicts = rejections.map {
                CSVImporter.Issue(line: lines[$0.rule.id] ?? 0, message: $0.reason.localizedDescription)
            }
            try finishImport(
                updated, imported: parsed.rows.count - rejections.count,
                issues: (parsed.issues + conflicts).sorted { $0.line < $1.line }.map { "Linha \($0.line): \($0.message)" })
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Saves the import and runs the pattern analysis on the result, so the report can
    /// point at blocks the new numbers revealed.
    private func finishImport(_ updated: RuleBook, imported: Int, issues: [String]) throws {
        let before = Set(suggestions.map(\.id))
        if updated != book { try commit(updated) }
        importReport = ImportReport(
            imported: imported, issues: issues,
            newSuggestions: suggestions.filter { !before.contains($0.id) })
    }

    /// Asks iOS to reload the list. Changes made during a reload trigger another one at the end.
    func sync() async {
        guard syncState != .syncing else {
            needsAnotherSync = true
            return
        }
        syncState = .syncing
        var outcome = SyncState.idle
        repeat {
            needsAnotherSync = false
            do {
                try await client.reload()
                outcome = .synced(Date())
            } catch {
                logger.error("Reload failed: \(String(describing: error), privacy: .public)")
                outcome = .failed(error.localizedDescription)
            }
        } while needsAnotherSync
        syncState = outcome
        await refreshStatus()
    }

    func refreshStatus() async {
        do {
            isExtensionEnabled = try await client.isEnabled()
        } catch {
            logger.error("Status unavailable: \(String(describing: error), privacy: .public)")
            isExtensionEnabled = nil
        }
    }

    func openSettings() async {
        do {
            try await client.openSettings()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private struct SavingDisabled: LocalizedError {
        let errorDescription: String? = "A lista salva não pôde ser lida. Feche e abra o app antes de mudar algo."
    }

    private func commit(_ updated: RuleBook) throws {
        guard canSave else { throw SavingDisabled() }
        try storage.save(updated)
        book = updated
        Task { await sync() }
    }
}
