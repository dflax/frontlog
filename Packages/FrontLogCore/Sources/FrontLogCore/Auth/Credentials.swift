import Foundation

public enum ProviderKind: String, Codable, Sendable, CaseIterable {
	case github
	case gitlab
}

/// A signed-in identity on one Git host.
public struct Account: Codable, Equatable, Identifiable, Sendable {
	public var id: String { "\(provider.rawValue):\(host.host ?? host.absoluteString):\(login)" }
	public var provider: ProviderKind
	/// The web address of the host, such as `https://github.com` or `https://gitlab.example.com`.
	public var host: URL
	public var login: String

	public init(provider: ProviderKind, host: URL, login: String) {
		self.provider = provider
		self.host = host
		self.login = login
	}

	/// Base of the REST API.
	public var apiBase: URL {
		switch provider {
		case .github where host.host == "github.com": URL(string: "https://api.github.com")!
		case .github: host.appending(path: "api/v3")
		case .gitlab: host.appending(path: "api/v4")
		}
	}

	/// True for github.com and gitlab.com, the hosts Front Log has an OAuth app on.
	public var supportsOAuth: Bool { host.host == "github.com" || host.host == "gitlab.com" }
}

/// OAuth tokens or a personal access token.
public struct Credential: Codable, Equatable, Sendable {
	public var accessToken: String
	public var refreshToken: String?
	public var expiresAt: Date?

	public init(accessToken: String, refreshToken: String? = nil, expiresAt: Date? = nil) {
		self.accessToken = accessToken
		self.refreshToken = refreshToken
		self.expiresAt = expiresAt
	}

	public func isExpired(at now: Date, leeway: TimeInterval = 60) -> Bool {
		guard let expiresAt else { return false }
		return now.addingTimeInterval(leeway) >= expiresAt
	}
}

/// What is kept in secure storage for one account.
public struct StoredAccount: Codable, Equatable, Sendable {
	public var account: Account
	public var credential: Credential

	public init(account: Account, credential: Credential) {
		self.account = account
		self.credential = credential
	}
}

/// Secure storage for accounts. The app uses the Keychain; tests use memory.
public protocol CredentialStore: Sendable {
	func all() throws -> [StoredAccount]
	func save(_ stored: StoredAccount) throws
	func delete(accountID: String) throws
}

public final class InMemoryCredentialStore: CredentialStore, @unchecked Sendable {
	private let lock = NSLock()
	private var items: [String: StoredAccount] = [:]

	public init() {}

	public func all() throws -> [StoredAccount] {
		lock.withLock { items.values.sorted { $0.account.id < $1.account.id } }
	}

	public func save(_ stored: StoredAccount) throws {
		lock.withLock { items[stored.account.id] = stored }
	}

	public func delete(accountID: String) throws {
		lock.withLock { _ = items.removeValue(forKey: accountID) }
	}
}
