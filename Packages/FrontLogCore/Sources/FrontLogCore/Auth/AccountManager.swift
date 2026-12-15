import Foundation
import Observation

/// The signed-in accounts, backed by secure storage.
@MainActor @Observable
public final class AccountManager {
	public private(set) var accounts: [Account] = []

	private let store: any CredentialStore
	private let transport: any HTTPTransport
	private let now: @Sendable () -> Date
	private var sessions: [String: AccountSession] = [:]

	public init(store: any CredentialStore, transport: any HTTPTransport, now: @escaping @Sendable () -> Date = { Date() }) {
		self.store = store
		self.transport = transport
		self.now = now
	}

	/// Reads saved accounts from secure storage.
	public func load() throws {
		let stored = try store.all()
		sessions = [:]
		for item in stored { sessions[item.account.id] = makeSession(item) }
		accounts = stored.map(\.account)
	}

	/// Adds an account from a token. Used for OAuth results and for personal access tokens.
	/// - Returns: The account, whose login was read from the host.
	@discardableResult
	public func add(provider: ProviderKind, host: URL, credential: Credential) async throws -> Account {
		let api = Account(provider: provider, host: host, login: "").apiBase
		let login: String
		switch provider {
		case .github: login = try await GitHubClient.login(apiBase: api, transport: transport, token: credential.accessToken)
		case .gitlab: login = try await GitLabClient.login(apiBase: api, transport: transport, token: credential.accessToken)
		}
		let account = Account(provider: provider, host: host, login: login)
		let stored = StoredAccount(account: account, credential: credential)
		try store.save(stored)
		sessions[account.id] = makeSession(stored)
		if !accounts.contains(account) { accounts.append(account) }
		return account
	}

	/// Removes the account and its credentials.
	public func signOut(_ account: Account) throws {
		try store.delete(accountID: account.id)
		sessions[account.id] = nil
		accounts.removeAll { $0 == account }
	}

	/// A client that signs requests with the account's token, refreshing it as needed.
	public func client(for account: Account) -> (any GitHostClient)? {
		guard let session = sessions[account.id] else { return nil }
		return makeClient(for: account, transport: transport, token: { try await session.accessToken() })
	}

	private func makeSession(_ stored: StoredAccount) -> AccountSession {
		let transport = transport
		let now = now
		let account = stored.account
		return AccountSession(stored: stored, store: store, now: now) { credential in
			switch account.provider {
			case .github: try await GitHubDeviceFlow(transport: transport, now: now).refresh(credential)
			case .gitlab: try await GitLabOAuth(transport: transport, host: account.host, now: now).refresh(credential)
			}
		}
	}
}
