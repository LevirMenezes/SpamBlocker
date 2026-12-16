import CallKit
import Foundation

/// Async wrapper around CXCallDirectoryManager with messages the person can act on.
struct CallDirectoryClient {
    enum ClientError: LocalizedError {
        case extensionMissing
        case disabled
        case loading
        case rejected(String)

        var errorDescription: String? {
            switch self {
            case .extensionMissing:
                return "A extensão de chamadas não está neste app. Reinstale sem remover as extensões (PlugIns)."
            case .disabled:
                return "O bloqueio está desligado. Ative em Ajustes pela aba Status."
            case .loading:
                return "O iOS ainda está carregando a lista. Tente de novo em instantes."
            case .rejected(let detail):
                return "O iOS recusou a lista: \(detail)"
            }
        }
    }

    /// Read from the installed app, because sideloading tools change the bundle identifiers.
    private let identifier: String? = {
        guard let folder = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return nil }
        return items.filter { $0.pathExtension == "appex" }.compactMap { Bundle(url: $0)?.bundleIdentifier }.first
    }()

    func reload() async throws {
        guard let identifier else { throw ClientError.extensionMissing }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: identifier) { error in
                if let error {
                    continuation.resume(throwing: Self.describe(error))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func isEnabled() async throws -> Bool {
        guard let identifier else { throw ClientError.extensionMissing }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(withIdentifier: identifier) { status, error in
                if let error {
                    continuation.resume(throwing: Self.describe(error))
                } else {
                    continuation.resume(returning: status == .enabled)
                }
            }
        }
    }

    func openSettings() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            CXCallDirectoryManager.sharedInstance.openSettings { error in
                if let error {
                    continuation.resume(throwing: Self.describe(error))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    private static func describe(_ error: Error) -> Error {
        guard let managerError = error as? CXErrorCodeCallDirectoryManagerError else { return error }
        switch managerError.code {
        case .noExtensionFound: return ClientError.extensionMissing
        case .extensionDisabled: return ClientError.disabled
        case .currentlyLoading: return ClientError.loading
        case .loadingInterrupted: return ClientError.rejected("o carregamento foi interrompido.")
        case .entriesOutOfOrder: return ClientError.rejected("números fora de ordem.")
        case .duplicateEntries: return ClientError.rejected("números repetidos.")
        case .maximumEntriesExceeded: return ClientError.rejected("números demais.")
        default: return ClientError.rejected("erro \(managerError.errorCode).")
        }
    }
}
