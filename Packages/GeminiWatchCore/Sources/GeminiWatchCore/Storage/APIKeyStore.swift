import Foundation
#if canImport(OSLog)
import OSLog
#endif
#if canImport(Security)
import Security
#endif

public enum KeychainError: Error, LocalizedError, Sendable, Equatable {
    case encodingFailed
    case unexpectedStatus(Int32)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Nije moguće pripremiti API ključ za spremanje."
        case let .unexpectedStatus(status):
            return "Greška Keychain pohrane (\(status))."
        }
    }
}

public protocol APIKeyStore: Sendable {
    func loadAPIKey() -> String?
    func saveAPIKey(_ key: String) throws
    func clearAPIKey() throws
}

public struct KeychainAPIKeyStore: APIKeyStore {
    private let service: String
    private let account: String

    #if canImport(OSLog)
    private static let logger = Logger(subsystem: "com.geminiwatch", category: "KeychainAPIKeyStore")
    #endif

    public init(
        service: String = "com.geminiwatch.api",
        account: String = "gemini_api_key"
    ) {
        self.service = service
        self.account = account
    }

    public func loadAPIKey() -> String? {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status != errSecSuccess {
            if status != errSecItemNotFound {
                #if canImport(OSLog)
                Self.logger.error("Keychain read failed with status \(status, privacy: .public)")
                #endif
            }
            return nil
        }

        guard let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return nil
        }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
        #else
        return nil
        #endif
    }

    public func saveAPIKey(_ key: String) throws {
        #if canImport(Security)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8), !trimmed.isEmpty else {
            throw KeychainError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        guard updateStatus == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(updateStatus)
        }

        var attributesToAdd = query
        attributesToAdd[kSecValueData as String] = data
        attributesToAdd[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(attributesToAdd as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainError.unexpectedStatus(addStatus)
        }
        #else
        throw KeychainError.unexpectedStatus(-1)
        #endif
    }

    public func clearAPIKey() throws {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
        #endif
    }
}
