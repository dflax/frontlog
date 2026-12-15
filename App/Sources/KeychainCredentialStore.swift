import FrontLogCore
import Foundation
import Security

struct KeychainError: Error, Equatable {
	var status: OSStatus
}

/// Keeps accounts and their tokens in the Keychain, one item per account. Nothing else stores credentials.
struct KeychainCredentialStore: CredentialStore {
	var service = "org.frontlog.accounts"

	private func base() -> [String: Any] {
		var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
		#if os(iOS)
		query[kSecUseDataProtectionKeychain as String] = true
		#endif
		return query
	}

	func all() throws -> [StoredAccount] {
		// The macOS Keychain cannot return data for many items at once, so list the accounts first, then read each.
		var query = base()
		query[kSecMatchLimit as String] = kSecMatchLimitAll
		query[kSecReturnAttributes as String] = true
		var result: CFTypeRef?
		let status = SecItemCopyMatching(query as CFDictionary, &result)
		if status == errSecItemNotFound { return [] }
		guard status == errSecSuccess, let items = result as? [[String: Any]] else { throw KeychainError(status: status) }
		return try items.compactMap { $0[kSecAttrAccount as String] as? String }.compactMap(read).sorted { $0.account.id < $1.account.id }
	}

	private func read(_ accountID: String) throws -> StoredAccount? {
		var query = base()
		query[kSecAttrAccount as String] = accountID
		query[kSecReturnData as String] = true
		var result: CFTypeRef?
		let status = SecItemCopyMatching(query as CFDictionary, &result)
		if status == errSecItemNotFound { return nil }
		guard status == errSecSuccess, let data = result as? Data else { throw KeychainError(status: status) }
		return try? JSONDecoder().decode(StoredAccount.self, from: data)
	}

	func save(_ stored: StoredAccount) throws {
		let data = try JSONEncoder().encode(stored)
		var query = base()
		query[kSecAttrAccount as String] = stored.account.id
		let update = [kSecValueData as String: data]
		let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
		if status == errSecSuccess { return }
		guard status == errSecItemNotFound else { throw KeychainError(status: status) }
		query[kSecValueData as String] = data
		query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
		let added = SecItemAdd(query as CFDictionary, nil)
		guard added == errSecSuccess else { throw KeychainError(status: added) }
	}

	func delete(accountID: String) throws {
		var query = base()
		query[kSecAttrAccount as String] = accountID
		let status = SecItemDelete(query as CFDictionary)
		guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
	}
}
