//
//  KeychainStore.swift
//  CGMate
//
//  Created by Blake K on 10/9/26.
//


import Foundation
import Security

enum KeychainStore {
    private static let service = "com.cgmate.secrets"
    
    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    static func set(_ value: String, for key: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        if value.isEmpty {
            SecItemDelete(base as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let update: [String: Any] = [kSecValueData as String: data]
        if SecItemUpdate(base as CFDictionary, update as CFDictionary) == errSecItemNotFound {
            var add = base
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }
    
    // Reads from Keychain; if empty, moves any old UserDefaults value across and deletes it.
    static func load(_ key: String) -> String {
        if let value = get(key), !value.isEmpty { return value }
        if let old = UserDefaults.standard.string(forKey: key), !old.isEmpty {
            set(old, for: key)
            UserDefaults.standard.removeObject(forKey: key)
            return old
        }
        return ""
    }
}
