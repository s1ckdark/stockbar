import Foundation
import Security

protocol ProviderCredentialStoring: AnyObject {
    func credential(for provider: StockQuoteProviderType) -> String?
    func setCredential(_ credential: String, for provider: StockQuoteProviderType) throws
}

final class KeychainProviderCredentialStore: ProviderCredentialStoring {
    private let service: String

    init(service: String = "com.s1ckdark.stockbar.stock-quote-credentials") {
        self.service = service
    }

    func credential(for provider: StockQuoteProviderType) -> String? {
        guard let account = account(for: provider) else { return nil }

        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    func setCredential(_ credential: String, for provider: StockQuoteProviderType) throws {
        guard let account = account(for: provider) else { return }
        let query = baseQuery(account: account)
        let value = credential.trimmingCharacters(in: .whitespacesAndNewlines)

        if value.isEmpty {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw KeychainCredentialError.operationFailed(status)
            }
            return
        }

        let data = Data(value.utf8)
        let updateStatus = SecItemUpdate(
            query as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw KeychainCredentialError.operationFailed(updateStatus)
        }

        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let addStatus = SecItemAdd(item as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw KeychainCredentialError.operationFailed(addStatus)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func account(for provider: StockQuoteProviderType) -> String? {
        switch provider {
        case .finnhub: return "finnhub"
        case .twelveData: return "twelve-data"
        case .yahooFinance: return nil
        case .alpaca: return "alpaca"
        }
    }
}

private enum KeychainCredentialError: LocalizedError {
    case operationFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .operationFailed(let status):
            let detail = SecCopyErrorMessageString(status, nil) as String?
            return detail ?? "Keychain error \(status)"
        }
    }
}
