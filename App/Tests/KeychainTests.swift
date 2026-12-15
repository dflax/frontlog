import FrontLogCore
import Foundation
import Security
import Testing
@testable import FrontLog

@Suite("Keychain credential store", .serialized)
struct KeychainTests {
	private let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "keychain-test")

	@Test("saves, updates, lists and deletes accounts")
	func roundTrip() throws {
		let store = KeychainCredentialStore(service: "org.frontlog.tests.\(UUID().uuidString)")
		defer { try? store.delete(accountID: account.id) }
		do {
			_ = try store.all()
		} catch let error as KeychainError where error.status == errSecMissingEntitlement {
			// Unsigned builds (CI, `CODE_SIGNING_ALLOWED=NO`) have no keychain entitlement, so there is nothing to test.
			return
		}
		#expect(try store.all().isEmpty)
		try store.save(StoredAccount(account: account, credential: Credential(accessToken: "one", refreshToken: "r")))
		try store.save(StoredAccount(account: account, credential: Credential(accessToken: "two")))
		let stored = try store.all()
		#expect(stored.count == 1)
		#expect(stored.first?.credential.accessToken == "two")
		try store.delete(accountID: account.id)
		#expect(try store.all().isEmpty)
		try store.delete(accountID: account.id)
	}
}

@Suite("App environment")
@MainActor
struct EnvironmentTests {
	@Test("UI test mode starts signed in with an in-memory host")
	func uiTestMode() async {
		let environment = AppEnvironment(arguments: ["-UITestHost"])
		#expect(environment.workspace.accounts.accounts == [UITestFixtures.account])
		await environment.workspace.loadAllRepositories()
		let repos = environment.workspace.repositories[UITestFixtures.account.id]?.value ?? []
		#expect(repos.map(\.fullName) == ["tester/demo", "tester/empty"])
	}
}
