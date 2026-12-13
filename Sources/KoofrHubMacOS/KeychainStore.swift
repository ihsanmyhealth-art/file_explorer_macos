import Foundation
import Security

final class KeychainStore {
    static let shared = KeychainStore()
    private let service = "com.example.koofrhub.macos"
    private let accountsKey = "cloud_accounts_v2"
    private let configKey = "hub_config_v2"
    private let pinsKey = "pinned_items_v2"
    private let pendingEditsKey = "pending_edits_v2"
    private let favoritesKey = "photo_favorites_v2"

    private init() {}

    // MARK: - Accounts (Stored in macOS Keychain)
    func loadAccounts() -> [CloudAccount] {
        guard let data = readKeychainData(account: accountsKey),
              let decoded = try? JSONDecoder().decode([CloudAccount].self, from: data) else {
            return []
        }
        return decoded
    }

    func saveAccounts(_ accounts: [CloudAccount]) {
        guard let data = try? JSONEncoder().encode(accounts) else { return }
        writeKeychainData(data, account: accountsKey)
    }

    // MARK: - App Preferences & State
    func loadConfig() -> HubConfig {
        guard let data = UserDefaults.standard.data(forKey: configKey),
              let cfg = try? JSONDecoder().decode(HubConfig.self, from: data) else {
            return HubConfig()
        }
        return cfg
    }

    func saveConfig(_ config: HubConfig) {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
    }

    func loadPins() -> [PinnedItem] {
        guard let data = UserDefaults.standard.data(forKey: pinsKey),
              let items = try? JSONDecoder().decode([PinnedItem].self, from: data) else {
            return []
        }
        return items
    }

    func savePins(_ pins: [PinnedItem]) {
        if let data = try? JSONEncoder().encode(pins) {
            UserDefaults.standard.set(data, forKey: pinsKey)
        }
    }

    func loadPendingEdits() -> [PendingEdit] {
        guard let data = UserDefaults.standard.data(forKey: pendingEditsKey),
              let edits = try? JSONDecoder().decode([PendingEdit].self, from: data) else {
            return []
        }
        return edits
    }

    func savePendingEdits(_ edits: [PendingEdit]) {
        if let data = try? JSONEncoder().encode(edits) {
            UserDefaults.standard.set(data, forKey: pendingEditsKey)
        }
    }

    func loadPhotoFavorites() -> Set<String> {
        let list = UserDefaults.standard.stringArray(forKey: favoritesKey) ?? []
        return Set(list)
    }

    func savePhotoFavorites(_ keys: Set<String>) {
        UserDefaults.standard.set(Array(keys), forKey: favoritesKey)
    }

    // MARK: - Raw Keychain Helpers
    private func writeKeychainData(_ data: Data, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private func readKeychainData(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }
}
