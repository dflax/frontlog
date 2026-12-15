import Foundation
import Observation

/// Drives the sign-in screens: GitHub's device flow, GitLab's browser flow, or a pasted token.
@MainActor @Observable
public final class SignInCoordinator {
	public enum State: Equatable, Sendable {
		case idle
		/// GitHub is waiting for the person to enter this code in a browser.
		case showingCode(DeviceCode)
		case working
		case failed(String)
	}

	/// What the browser sheet needs for GitLab, and what is needed to finish afterwards.
	public struct GitLabRequest: Sendable {
		public var url: URL
		public var state: String
		var pkce: PKCE
	}

	public private(set) var state: State = .idle

	private let accounts: AccountManager
	private let transport: any HTTPTransport
	private let now: @Sendable () -> Date
	private let sleep: @Sendable (Duration) async throws -> Void

	public init(
		accounts: AccountManager,
		transport: any HTTPTransport,
		now: @escaping @Sendable () -> Date = { Date() },
		sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
	) {
		self.accounts = accounts
		self.transport = transport
		self.now = now
		self.sleep = sleep
	}

	private func fail(_ error: any Error) {
		state = .failed(Workspace.message(error))
	}

	/// Runs the whole device flow. Cancelling the surrounding task abandons it quietly.
	@discardableResult
	public func signInWithGitHub() async -> Account? {
		let flow = GitHubDeviceFlow(transport: transport, now: now, sleep: sleep)
		do {
			let code = try await flow.start()
			state = .showingCode(code)
			let credential = try await flow.waitForToken(code)
			state = .working
			let account = try await accounts.add(provider: .github, host: URL(string: "https://github.com")!, credential: credential)
			state = .idle
			return account
		} catch is CancellationError {
			state = .idle
			return nil
		} catch {
			fail(error)
			return nil
		}
	}

	public func beginGitLab(host: URL = URL(string: "https://gitlab.com")!) -> GitLabRequest {
		let pkce = PKCE.generate()
		let state = UUID().uuidString
		let url = GitLabOAuth(transport: transport, host: host, now: now).authorizationURL(state: state, pkce: pkce)
		return GitLabRequest(url: url, state: state, pkce: pkce)
	}

	@discardableResult
	public func finishGitLab(_ request: GitLabRequest, callback: URL) async -> Account? {
		state = .working
		do {
			let host = URL(string: "https://gitlab.com")!
			let credential = try await GitLabOAuth(transport: transport, host: host, now: now)
				.exchange(callback: callback, expectedState: request.state, pkce: request.pkce)
			let account = try await accounts.add(provider: .gitlab, host: host, credential: credential)
			state = .idle
			return account
		} catch {
			fail(error)
			return nil
		}
	}

	/// The person cancelled the browser sheet.
	public func cancelGitLab() { state = .idle }

	/// Signs in with a personal access token, for self-hosted servers and other cases without an OAuth app.
	@discardableResult
	public func signIn(provider: ProviderKind, host: URL, token: String) async -> Account? {
		state = .working
		do {
			let account = try await accounts.add(
				provider: provider, host: host, credential: Credential(accessToken: token.trimmingCharacters(in: .whitespacesAndNewlines))
			)
			state = .idle
			return account
		} catch {
			fail(error)
			return nil
		}
	}

	public func reset() { state = .idle }
}
