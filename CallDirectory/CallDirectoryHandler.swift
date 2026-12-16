import CallKit
import OSLog
import SpamCore

/// Runs when iOS (re)loads the list, never during a call: it only hands over numbers.
final class CallDirectoryHandler: CXCallDirectoryProvider {
    private let logger = Logger(subsystem: "SpamBlocker.CallDirectory", category: "reload")

    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self
        do {
            let data = try loadDirectory()
            if context.isIncremental {
                context.removeAllBlockingEntries()
                context.removeAllIdentificationEntries()
            }
            var blocked = 0
            try DirectoryFile.forEach(.block, in: data) { first, last, _ in
                autoreleasepool {
                    for number in first...last {
                        context.addBlockingEntry(withNextSequentialPhoneNumber: number)
                    }
                }
                blocked += Int(last - first) + 1
            }
            var identified = 0
            try DirectoryFile.forEach(.identify, in: data) { first, last, label in
                autoreleasepool {
                    for number in first...last {
                        context.addIdentificationEntry(withNextSequentialPhoneNumber: number, label: label)
                    }
                }
                identified += Int(last - first) + 1
            }
            logger.notice("Loaded \(blocked) blocked and \(identified) identified numbers")
            context.completeRequest()
        } catch {
            logger.error("Reload failed: \(String(describing: error), privacy: .public)")
            context.cancelRequest(withError: error)
        }
    }

    private func loadDirectory() throws -> Data {
        guard let folder = AppGroup.containerURL() else {
            logger.error("App Group unavailable, using the bundled seed.csv")
            return try bundledDirectory()
        }
        let file = folder.appendingPathComponent(RuleStorage.directoryFileName)
        // No file yet means that the person has not saved any rule.
        guard FileManager.default.fileExists(atPath: file.path) else { return DirectoryFile.encode(RuleBook()) }
        return try Data(contentsOf: file, options: .mappedIfSafe)
    }

    /// Fallback for installs whose signature dropped the App Group: the list comes with the build.
    private func bundledDirectory() throws -> Data {
        guard let url = Bundle.main.url(forResource: "seed", withExtension: "csv") else {
            return DirectoryFile.encode(RuleBook())
        }
        var book = RuleBook()
        book.merge(try CSVImporter.parse(Data(contentsOf: url)).rows.map(\.rule))
        return DirectoryFile.encode(book)
    }
}

extension CallDirectoryHandler: CXCallDirectoryExtensionContextDelegate {
    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext, withError error: Error) {
        logger.error("Request failed: \(String(describing: error), privacy: .public)")
    }
}
