import FrontLogCore
import Foundation
import Observation

/// Builds the objects the screens share. In UI-test mode (`-UITestHost`) the network and Keychain are
/// replaced by an in-memory Git host so tests need no sign-in.
@MainActor @Observable
final class AppEnvironment {
	let workspace: Workspace
	let signIn: SignInCoordinator

	init(arguments: [String] = ProcessInfo.processInfo.arguments) {
		if arguments.contains("-UITestHost") {
			let host = UITestFixtures.makeHost()
			let store = InMemoryCredentialStore()
			let transport = URLSessionTransport()
			let accounts = AccountManager(store: store, transport: transport)
			try? store.save(StoredAccount(account: UITestFixtures.account, credential: Credential(accessToken: "ui-test")))
			try? accounts.load()
			workspace = Workspace(accounts: accounts, preferences: InMemoryPreferences(), clientOverride: { _ in host })
			signIn = SignInCoordinator(accounts: accounts, transport: transport)
		} else {
			let transport = URLSessionTransport()
			let accounts = AccountManager(store: KeychainCredentialStore(), transport: transport)
			try? accounts.load()
			workspace = Workspace(accounts: accounts, preferences: DefaultsPreferences())
			signIn = SignInCoordinator(accounts: accounts, transport: transport)
		}
	}
}
