//
//  SessionStore.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import Foundation
import Security

enum KeychainError: LocalizedError {
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain error (\(status)): \(message)"
            }
            return "Keychain error (\(status))."
        }
    }
}

struct SessionStore: Sendable {
    static let shared = SessionStore()

    private let service = "ao3-cli"
    private let account = "session-cookies"

    // MARK: - High-Level Cookie Persistence

    /// Extracts AO3 cookies across all usable AO3 mirror hosts from `storage` and stores them encrypted in macOS Keychain.
    func saveCookies(from storage: HTTPCookieStorage) throws {
        var seen: Set<String> = []
        var collected: [HTTPCookie] = []

        for host in AO3Host.usableHosts {
            var components = URLComponents()
            components.scheme = "https"
            components.host = host.rawValue
            guard let url = components.url, let cookies = storage.cookies(for: url) else {
                continue
            }
            for cookie in cookies {
                let key = "\(cookie.name)|\(cookie.domain)|\(cookie.path)"
                if seen.insert(key).inserted {
                    collected.append(cookie)
                }
            }
        }

        let stored = collected.map(StoredCookie.init)
        let data = try JSONEncoder().encode(stored)
        try saveToKeychain(data)
    }

    /// Loads saved AO3 cookies from macOS Keychain and injects them into `storage`.
    @discardableResult
    func restoreCookies(into storage: HTTPCookieStorage) throws -> Int {
        guard let data = try loadFromKeychain() else {
            return 0
        }

        let stored = try JSONDecoder().decode([StoredCookie].self, from: data)
        let cookies = stored.compactMap { $0.toHTTPCookie() }
        for cookie in cookies {
            storage.setCookie(cookie)
        }
        return cookies.count
    }

    /// Removes persisted AO3 session cookies from macOS Keychain.
    func clearCookies() throws {
        try deleteFromKeychain()
    }

    // MARK: - Keychain Primitives

    private func saveToKeychain(_ data: Data) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        var addQuery = query
        addQuery.merge(attributes) { _, new in new }

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            guard updateStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(updateStatus)
            }
        } else if status != errSecSuccess {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    private func loadFromKeychain() throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.unexpectedStatus(status)
        }
        return data
    }

    private func deleteFromKeychain() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}
