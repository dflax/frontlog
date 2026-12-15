import Foundation

/// Hands out a valid access token for one account, refreshing it when it has expired.
public actor AccountSession {
	public let account: Account
	private var credential: Credential
	private let store: any CredentialStore
	private let refresher: @Sendable (Credential) async throws -> Credential
	private let now: @Sendable () -> Date

	public init(
		stored: StoredAccount,
		store: any CredentialStore,
		now: @escaping @Sendable () -> Date = { Date() },
		refresher: @escaping @Sendable (Credential) async throws -> Credential
	) {
		account = stored.account
		credential = stored.credential
		self.store = store
		self.now = now
		self.refresher = refresher
	}

	/// A token that is good to use now. Throws `HostError.unauthorized` when it cannot be renewed,
	/// which means the person must sign in again.
	public func accessToken() async throws -> String {
		guard credential.isExpired(at: now()) else { return credential.accessToken }
		do {
			let renewed = try await refresher(credential)
			credential = renewed
			try store.save(StoredAccount(account: account, credential: renewed))
		} catch {
			throw HostError.unauthorized
		}
		return credential.accessToken
	}
}

/// Creates the right client for an account.
public func makeClient(
	for account: Account, transport: any HTTPTransport, token: @escaping @Sendable () async throws -> String
) -> any GitHostClient {
	switch account.provider {
	case .github: GitHubClient(apiBase: account.apiBase, transport: transport, token: token)
	case .gitlab: GitLabClient(apiBase: account.apiBase, transport: transport, token: token)
	}
}
