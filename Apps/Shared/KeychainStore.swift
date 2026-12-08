import Foundation
import Security

/// Small store for the remote pairing code (C4).
/// iPhone: the Keychain. Mac: UserDefaults, because development builds are re-signed on every build and the
/// login keychain then asks for the password each launch (see docs/apple/DEVIATIONS.md). Switch the Mac to the
/// data-protection keychain once the app is signed with a team identity.
enum KeychainStore {
    private static let service = "app.encore.remote"

    static func string(for account: String) -> String? {
        #if os(macOS)
        return UserDefaults.standard.string(forKey: "keychain." + account)
        #else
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
        #endif
    }

    static func set(_ value: String?, for account: String) {
        #if os(macOS)
        UserDefaults.standard.set(value, forKey: "keychain." + account)
        #else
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
        #endif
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
