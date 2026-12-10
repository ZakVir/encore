import Foundation
import Security

/// Small store for the remote pairing code (C4) and the host's Anthropic API key.
/// iPhone: the Keychain. Mac: the pairing code stays in UserDefaults, because development builds are re-signed on
/// every build and the login keychain then asks for the password each launch (see docs/apple/DEVIATIONS.md).
/// Secrets (the API key) always go in the real Keychain on both, even if macOS asks once to allow access.
enum KeychainStore {
    private static let service = "app.encore.remote"

    /// Account name for the host's own Anthropic API key (Mac Settings › Claude). Never log or print the value.
    static let anthropicAPIKeyAccount = "anthropic-api-key"

    /// Accounts that must never sit in plain preferences.
    private static let secretAccounts: Set<String> = [anthropicAPIKeyAccount]

    static func string(for account: String) -> String? {
        #if os(macOS)
        guard secretAccounts.contains(account) else { return UserDefaults.standard.string(forKey: "keychain." + account) }
        return keychainString(for: account)
        #else
        return keychainString(for: account)
        #endif
    }

    private static func keychainString(for account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String?, for account: String) {
        #if os(macOS)
        guard secretAccounts.contains(account) else {
            UserDefaults.standard.set(value, forKey: "keychain." + account)
            return
        }
        UserDefaults.standard.removeObject(forKey: "keychain." + account) // never leave a secret in preferences
        setKeychain(value, for: account)
        #else
        setKeychain(value, for: account)
        #endif
    }

    private static func setKeychain(_ value: String?, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var item = base
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    /// One-time move of a value stored in UserDefaults by earlier builds.
    static func migrate(defaultsKey: String, to account: String) {
        #if os(macOS)
        if string(for: account) == nil, let old = UserDefaults.standard.string(forKey: defaultsKey) { set(old, for: account) }
        #else
        if string(for: account) == nil, let old = UserDefaults.standard.string(forKey: defaultsKey) {
            set(old, for: account)
        }
        #endif
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
