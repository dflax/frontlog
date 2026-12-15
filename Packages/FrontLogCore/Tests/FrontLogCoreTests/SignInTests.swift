import Foundation
import Testing
@testable import FrontLogCore

@MainActor @Suite struct SignInCoordinatorTests {
	private func make(_ transport: StubTransport, sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in }) -> (SignInCoordinator, AccountManager) {
		let manager = AccountManager(store: InMemoryCredentialStore(), transport: transport)
		return (SignInCoordinator(accounts: manager, transport: transport, sleep: sleep), manager)
	}

	@Test func githubDeviceFlowShowsTheCodeThenSignsIn() async throws {
		let transport = StubTransport()
		transport.on("device/code", json: #"{"device_code":"d","user_code":"AB-12","verification_uri":"https://github.com/login/device","interval":1}"#)
		transport.on("access_token", json: #"{"access_token":"tok","refresh_token":"r","expires_in":3600}"#)
		transport.on("api.github.com/user", json: #"{"login":"dflax"}"#)
		let (coordinator, manager) = make(transport)
		#expect(coordinator.state == .idle)
		let account = await coordinator.signInWithGitHub()
		#expect(account?.login == "dflax")
		#expect(manager.accounts.count == 1)
		#expect(coordinator.state == .idle)
	}

	@Test func theCodeIsVisibleWhileWaiting() async throws {
		let transport = StubTransport()
		transport.on("device/code", json: #"{"device_code":"d","user_code":"AB-12","verification_uri":"https://github.com/login/device"}"#)
		transport.on("access_token", json: #"{"error":"authorization_pending"}"#)
		let (coordinator, _) = make(transport, sleep: { _ in try await Task.sleep(for: .milliseconds(20)) })
		let task = Task { await coordinator.signInWithGitHub() }
		try await Task.sleep(for: .milliseconds(80))
		guard case .showingCode(let code) = coordinator.state else { Issue.record("expected code"); return }
		#expect(code.userCode == "AB-12")
		task.cancel()
		#expect(await task.value == nil)
		#expect(coordinator.state == .idle)
	}

	@Test func theRealSleepIsUsedByDefault() async throws {
		let transport = StubTransport()
		let manager = AccountManager(store: InMemoryCredentialStore(), transport: transport)
		let coordinator = SignInCoordinator(accounts: manager, transport: transport)
		transport.on("device/code", json: #"{"device_code":"d","user_code":"u","verification_uri":"https://github.com/login/device","interval":0}"#)
		transport.on("access_token", json: #"{"error":"access_denied"}"#)
		#expect(await coordinator.signInWithGitHub() == nil)
		#expect(coordinator.state == .failed("Sign-in was denied."))
	}

	@Test func githubFailuresAreShown() async {
		let transport = StubTransport()
		transport.on("device/code", json: #"{"error":"device_flow_disabled","error_description":"Device flow is off"}"#)
		let (coordinator, manager) = make(transport)
		#expect(await coordinator.signInWithGitHub() == nil)
		#expect(coordinator.state == .failed("Device flow is off"))
		#expect(manager.accounts.isEmpty)
		coordinator.reset()
		#expect(coordinator.state == .idle)
	}

	@Test func gitlabBrowserFlowRoundTrips() async throws {
		let transport = StubTransport()
		transport.on("oauth/token", json: #"{"access_token":"gl","refresh_token":"r","expires_in":7200}"#)
		transport.on("api/v4/user", json: #"{"username":"dan"}"#)
		let (coordinator, manager) = make(transport)
		let request = coordinator.beginGitLab()
		#expect(request.url.host == "gitlab.com")
		let callback = URL(string: "frontlog://oauth/gitlab?code=c&state=\(request.state)")!
		let account = await coordinator.finishGitLab(request, callback: callback)
		#expect(account?.login == "dan")
		#expect(manager.accounts.count == 1)
		#expect(coordinator.state == .idle)
	}

	@Test func gitlabMismatchesAndCancellationAreHandled() async {
		let transport = StubTransport()
		let (coordinator, _) = make(transport)
		let request = coordinator.beginGitLab(host: URL(string: "https://gitlab.com")!)
		let bad = URL(string: "frontlog://oauth/gitlab?code=c&state=wrong")!
		#expect(await coordinator.finishGitLab(request, callback: bad) == nil)
		#expect(coordinator.state == .failed("The sign-in response did not match the request."))
		coordinator.cancelGitLab()
		#expect(coordinator.state == .idle)
	}

	@Test func tokenSignInTrimsAndReportsRejections() async {
		let transport = StubTransport()
		transport.on("git.example.com/api/v4/user", json: #"{"username":"dan"}"#)
		let (coordinator, manager) = make(transport)
		let account = await coordinator.signIn(provider: .gitlab, host: URL(string: "https://git.example.com")!, token: "  pat\n")
		#expect(account?.login == "dan")
		#expect(transport.requests[0].headers["Authorization"] == "Bearer pat")
		#expect(manager.accounts.count == 1)

		let rejecting = StubTransport()
		rejecting.on("/user", HTTPResponse(status: 401))
		let (second, _) = make(rejecting)
		#expect(await second.signIn(provider: .github, host: URL(string: "https://github.com")!, token: "bad") == nil)
		#expect(second.state == .failed("Your sign-in expired. Sign in again."))
	}
}
