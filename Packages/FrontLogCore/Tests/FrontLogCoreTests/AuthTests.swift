import Foundation
import Testing
@testable import FrontLogCore

private let epoch = Date(timeIntervalSince1970: 1_000_000)

@Suite struct HTTPTests {
	@Test func formEncodingEscapesReservedCharacters() {
		#expect(formEncode([("a b", "x&y=z"), ("k", "é")]) == "a%20b=x%26y%3Dz&k=%C3%A9")
	}

	@Test func requestHelpers() throws {
		let url = URL(string: "https://example.com/x")!
		let form = HTTPRequest.form(url, [("a", "1")])
		#expect(form.method == "POST")
		#expect(form.headers["Content-Type"] == "application/x-www-form-urlencoded")
		#expect(String(decoding: form.body ?? Data(), as: UTF8.self) == "a=1")
		struct Body: Encodable { var n = 1 }
		let json = try HTTPRequest.json(url, Body())
		#expect(json.headers["Content-Type"] == "application/json")
		#expect(String(decoding: json.body ?? Data(), as: UTF8.self) == "{\"n\":1}")
		let defaulted = HTTPRequest(url: url)
		#expect(defaulted.method == "GET")
	}

	@Test func responseHelpers() throws {
		let ok = HTTPResponse(status: 200, data: Data("{\"a\":1}".utf8))
		#expect(ok.isSuccess)
		#expect(ok.text == "{\"a\":1}")
		struct A: Decodable { var a: Int }
		#expect(try ok.decoded(A.self).a == 1)
		try ok.requireSuccess()
	}

	@Test(arguments: [
		(401, HostError.unauthorized), (404, .notFound), (409, .conflict), (429, .rateLimited),
		(500, .http(status: 500, message: "boom")),
	])
	func statusesMapToErrors(status: Int, expected: HostError) {
		let response = HTTPResponse(status: status, data: Data("boom".utf8))
		#expect(throws: expected) { try response.requireSuccess() }
	}

	@Test func exhaustedGitHubRateLimitIsReported() {
		let limited = HTTPResponse(status: 403, headers: ["x-ratelimit-remaining": "0"])
		#expect(throws: HostError.rateLimited) { try limited.requireSuccess() }
		let forbidden = HTTPResponse(status: 403, data: Data("no".utf8))
		#expect(throws: HostError.http(status: 403, message: "no")) { try forbidden.requireSuccess() }
	}

	@Test func nonHTTPResponsesAreRejected() async {
		let configuration = URLSessionConfiguration.ephemeral
		configuration.protocolClasses = [NonHTTPProtocol.self]
		await #expect(throws: HostError.malformedResponse) {
			try await URLSessionTransport(session: URLSession(configuration: configuration)).send(HTTPRequest(url: URL(string: "https://example.test/")!))
		}
		_ = URLSessionTransport()
	}

	@Test func urlSessionTransportReadsStatusBodyAndHeaders() async throws {
		let session = URLSession(configuration: {
			let configuration = URLSessionConfiguration.ephemeral
			configuration.protocolClasses = [EchoProtocol.self]
			return configuration
		}())
		var request = HTTPRequest(url: URL(string: "https://example.test/echo")!, method: "PUT", headers: ["X-Test": "1"], body: Data("hi".utf8))
		request.headers["Accept"] = "text/plain"
		let response = try await URLSessionTransport(session: session).send(request)
		#expect(response.status == 201)
		#expect(response.headers["x-seen"] == "PUT 1")
		#expect(response.text == "hi")
	}
}

final class NonHTTPProtocol: URLProtocol, @unchecked Sendable {
	override class func canInit(with request: URLRequest) -> Bool { true }
	override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
	override func startLoading() {
		client?.urlProtocol(self, didReceive: URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil), cacheStoragePolicy: .notAllowed)
		client?.urlProtocolDidFinishLoading(self)
	}
	override func stopLoading() {}
}

/// Answers every request with its own method, header and body so the transport's mapping can be checked.
final class EchoProtocol: URLProtocol, @unchecked Sendable {
	override class func canInit(with request: URLRequest) -> Bool { true }
	override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
	override func startLoading() {
		var body = Data()
		if let stream = request.httpBodyStream {
			stream.open()
			var buffer = [UInt8](repeating: 0, count: 1024)
			while stream.hasBytesAvailable {
				let count = stream.read(&buffer, maxLength: buffer.count)
				if count <= 0 { break }
				body.append(buffer, count: count)
			}
			stream.close()
		}
		let seen = "\(request.httpMethod ?? "") \(request.value(forHTTPHeaderField: "X-Test") ?? "")"
		let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: ["X-Seen": seen])!
		client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
		client?.urlProtocol(self, didLoad: body)
		client?.urlProtocolDidFinishLoading(self)
	}
	override func stopLoading() {}
}

@Suite struct CredentialTests {
	@Test func accountDerivesIDAndAPIBase() {
		let github = Account(provider: .github, host: URL(string: "https://github.com")!, login: "dflax")
		#expect(github.id == "github:github.com:dflax")
		#expect(github.apiBase.absoluteString == "https://api.github.com")
		#expect(github.supportsOAuth)
		let enterprise = Account(provider: .github, host: URL(string: "https://git.example.com")!, login: "a")
		#expect(enterprise.apiBase.absoluteString == "https://git.example.com/api/v3")
		#expect(!enterprise.supportsOAuth)
		let gitlab = Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "a")
		#expect(gitlab.apiBase.absoluteString == "https://gitlab.com/api/v4")
		#expect(gitlab.supportsOAuth)
		#expect(ProviderKind.allCases.count == 2)
		#expect(Account(provider: .github, host: URL(string: "file:///x")!, login: "a").id == "github:file:///x:a")
	}

	@Test func credentialExpiry() {
		#expect(!Credential(accessToken: "t").isExpired(at: epoch))
		let soon = Credential(accessToken: "t", expiresAt: epoch.addingTimeInterval(30))
		#expect(soon.isExpired(at: epoch))
		let later = Credential(accessToken: "t", expiresAt: epoch.addingTimeInterval(3600))
		#expect(!later.isExpired(at: epoch))
	}

	@Test func inMemoryStoreSavesReplacesAndDeletes() throws {
		let store = InMemoryCredentialStore()
		let account = Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "a")
		try store.save(StoredAccount(account: account, credential: Credential(accessToken: "1")))
		try store.save(StoredAccount(account: account, credential: Credential(accessToken: "2")))
		#expect(try store.all().map(\.credential.accessToken) == ["2"])
		try store.delete(accountID: account.id)
		#expect(try store.all().isEmpty)
	}
}

@Suite struct DeviceFlowTests {
	private func flow(_ transport: StubTransport, sleeps: Sleeps = Sleeps()) -> GitHubDeviceFlow {
		GitHubDeviceFlow(transport: transport, clientID: "cid", now: { epoch }, sleep: { await sleeps.record($0) })
	}

	actor Sleeps {
		var durations: [Duration] = []
		func record(_ value: Duration) { durations.append(value) }
	}

	@Test func startReturnsTheCodeToShow() async throws {
		let transport = StubTransport()
		transport.on("POST https://github.com/login/device/code", json: #"{"device_code":"d","user_code":"AB-12","verification_uri":"https://github.com/login/device","interval":7}"#)
		let code = try await flow(transport).start()
		#expect(code == DeviceCode(deviceCode: "d", userCode: "AB-12", verificationURI: URL(string: "https://github.com/login/device")!, interval: 7))
		#expect(transport.bodyText(transport.requests[0]) == "client_id=cid")
	}

	@Test func startDefaultsTheIntervalAndReportsFailures() async throws {
		let transport = StubTransport()
		transport.on("device/code", json: #"{"device_code":"d","user_code":"u","verification_uri":"https://github.com/login/device"}"#)
		#expect(try await flow(transport).start().interval == 5)

		let failing = StubTransport()
		failing.on("device/code", json: #"{"error":"device_flow_disabled","error_description":"Device flow is off"}"#)
		await #expect(throws: HostError.signInFailed("Device flow is off")) { try await flow(failing).start() }

		let bare = StubTransport()
		bare.on("device/code", json: #"{"error":"x"}"#)
		await #expect(throws: HostError.signInFailed("x")) { try await flow(bare).start() }

		let empty = StubTransport()
		empty.on("device/code", json: "{}")
		await #expect(throws: HostError.signInFailed("GitHub did not return a device code")) { try await flow(empty).start() }
	}

	private let code = DeviceCode(deviceCode: "d", userCode: "u", verificationURI: URL(string: "https://github.com/login/device")!, interval: 5)

	@Test func pollingWaitsThroughPendingAndSlowDownThenReturnsTokens() async throws {
		let transport = StubTransport()
		transport.on(
			"access_token",
			HTTPResponse(status: 200, data: Data(#"{"error":"authorization_pending"}"#.utf8)),
			HTTPResponse(status: 200, data: Data(#"{"error":"slow_down","interval":10}"#.utf8)),
			HTTPResponse(status: 200, data: Data(#"{"error":"slow_down"}"#.utf8)),
			HTTPResponse(status: 200, data: Data(#"{"access_token":"a","refresh_token":"r","expires_in":3600}"#.utf8))
		)
		let sleeps = Sleeps()
		let credential = try await flow(transport, sleeps: sleeps).waitForToken(code)
		#expect(credential == Credential(accessToken: "a", refreshToken: "r", expiresAt: epoch.addingTimeInterval(3600)))
		#expect(await sleeps.durations == [.seconds(5), .seconds(5), .seconds(10), .seconds(15)])
		#expect(transport.bodyText(transport.requests[0]).contains("grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code"))
	}

	@Test(arguments: [
		("expired_token", "The code expired. Start again."), ("access_denied", "Sign-in was denied."), ("weird", "weird"),
	])
	func pollingStopsOnTerminalErrors(error: String, message: String) async {
		let transport = StubTransport()
		transport.on("access_token", json: "{\"error\":\"\(error)\"}")
		await #expect(throws: HostError.signInFailed(message)) { try await flow(transport).waitForToken(code) }
	}

	@Test func pollingPropagatesHTTPFailures() async {
		let transport = StubTransport()
		transport.on("access_token", HTTPResponse(status: 500, data: Data("down".utf8)))
		await #expect(throws: HostError.http(status: 500, message: "down")) { try await flow(transport).waitForToken(code) }
	}

	@Test func refreshExchangesTheRefreshToken() async throws {
		let transport = StubTransport()
		transport.on("access_token", json: #"{"access_token":"new","refresh_token":"r2","expires_in":60}"#)
		let renewed = try await flow(transport).refresh(Credential(accessToken: "old", refreshToken: "r1"))
		#expect(renewed.accessToken == "new")
		#expect(transport.bodyText(transport.requests[0]) == "client_id=cid&grant_type=refresh_token&refresh_token=r1")
		await #expect(throws: HostError.unauthorized) { try await flow(transport).refresh(Credential(accessToken: "x")) }
	}

	@Test func refreshFailureIsReported() async {
		let transport = StubTransport()
		transport.on("access_token", json: #"{"error":"bad_refresh_token","error_description":"expired"}"#)
		await #expect(throws: HostError.signInFailed("expired")) {
			try await flow(transport).refresh(Credential(accessToken: "x", refreshToken: "r"))
		}
	}

	@Test func defaultsUseTheRegisteredClientAndRealClock() async throws {
		let defaults = GitHubDeviceFlow(transport: StubTransport())
		#expect(defaults.clientID == ProviderRegistrations.githubClientID)
		#expect(defaults.now().timeIntervalSinceNow < 1)
		try await defaults.sleep(.milliseconds(1))
	}
}

@Suite struct GitLabOAuthTests {
	private func oauth(_ transport: StubTransport) -> GitLabOAuth {
		GitLabOAuth(transport: transport, host: URL(string: "https://gitlab.example.com")!, clientID: "cid", redirectURI: "frontlog://oauth/gitlab", now: { epoch })
	}

	@Test func pkceChallengeMatchesRFCExample() {
		let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
		#expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
	}

	@Test func generatedVerifiersAreUniqueAndUnpadded() {
		let a = PKCE.generate()
		let b = PKCE.generate()
		#expect(a.verifier != b.verifier)
		#expect(a.verifier.count == 43)
		#expect(!a.verifier.contains("=") && !a.verifier.contains("+") && !a.verifier.contains("/"))
	}

	@Test func authorizationURLCarriesPKCEAndState() throws {
		let url = oauth(StubTransport()).authorizationURL(state: "s1", pkce: PKCE(verifier: "v"))
		let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
		#expect(url.host == "gitlab.example.com")
		#expect(url.path == "/oauth/authorize")
		#expect(items["code_challenge_method"] == "S256")
		#expect(items["state"] == "s1")
		#expect(items["redirect_uri"] == "frontlog://oauth/gitlab")
		#expect(items["scope"] == "api read_user")
		#expect(items["client_id"] == "cid")
		#expect(items["response_type"] == "code")
		#expect(items["code_challenge"] == PKCE(verifier: "v").challenge)
	}

	@Test func exchangeTradesTheCodeForTokens() async throws {
		let transport = StubTransport()
		transport.on("POST https://gitlab.example.com/oauth/token", json: #"{"access_token":"a","refresh_token":"r","expires_in":7200}"#)
		let credential = try await oauth(transport).exchange(callback: URL(string: "frontlog://oauth/gitlab?code=c1&state=s1")!, expectedState: "s1", pkce: PKCE(verifier: "v"))
		#expect(credential == Credential(accessToken: "a", refreshToken: "r", expiresAt: epoch.addingTimeInterval(7200)))
		let body = transport.bodyText(transport.requests[0])
		#expect(body.contains("grant_type=authorization_code") && body.contains("code=c1") && body.contains("code_verifier=v"))
		#expect(body.contains("redirect_uri=frontlog%3A%2F%2Foauth%2Fgitlab"))
	}

	@Test func exchangeRejectsBadCallbacks() async {
		let transport = StubTransport()
		let flow = oauth(transport)
		let pkce = PKCE(verifier: "v")
		await #expect(throws: HostError.signInFailed("nope")) {
			try await flow.exchange(callback: URL(string: "frontlog://oauth/gitlab?error=access_denied&error_description=nope")!, expectedState: "s", pkce: pkce)
		}
		await #expect(throws: HostError.signInFailed("access_denied")) {
			try await flow.exchange(callback: URL(string: "frontlog://oauth/gitlab?error=access_denied")!, expectedState: "s", pkce: pkce)
		}
		await #expect(throws: HostError.signInFailed("The sign-in response did not match the request.")) {
			try await flow.exchange(callback: URL(string: "frontlog://oauth/gitlab?code=c&state=other")!, expectedState: "s", pkce: pkce)
		}
		await #expect(throws: HostError.signInFailed("The sign-in response did not match the request.")) {
			try await flow.exchange(callback: URL(string: "frontlog://oauth/gitlab?state=s")!, expectedState: "s", pkce: pkce)
		}
		await #expect(throws: HostError.signInFailed("The sign-in response did not match the request.")) {
			try await flow.exchange(callback: URL(string: "frontlog://oauth/gitlab")!, expectedState: "s", pkce: pkce)
		}
		#expect(transport.requests.isEmpty)
	}

	@Test func exchangeReportsRejectedCodes() async {
		let transport = StubTransport()
		transport.on("oauth/token", json: #"{"error":"invalid_grant","error_description":"bad code"}"#, status: 400)
		let pkce = PKCE(verifier: "v")
		let callback = URL(string: "frontlog://oauth/gitlab?code=c&state=s")!
		await #expect(throws: HostError.signInFailed("bad code")) { try await oauth(transport).exchange(callback: callback, expectedState: "s", pkce: pkce) }

		let opaque = StubTransport()
		opaque.on("oauth/token", HTTPResponse(status: 502, data: Data("<html>".utf8)))
		await #expect(throws: HostError.signInFailed("GitLab rejected the sign-in (502).")) { try await oauth(opaque).exchange(callback: callback, expectedState: "s", pkce: pkce) }
	}

	@Test func tokenResponseWithoutTokenIsAFailure() async {
		let transport = StubTransport()
		transport.on("oauth/token", json: "{}")
		await #expect(throws: HostError.signInFailed("No token returned")) {
			try await oauth(transport).exchange(callback: URL(string: "frontlog://oauth/gitlab?code=c&state=s")!, expectedState: "s", pkce: PKCE(verifier: "v"))
		}
	}

	@Test func refreshUsesTheRefreshToken() async throws {
		let transport = StubTransport()
		transport.on("oauth/token", json: #"{"access_token":"n"}"#)
		let renewed = try await oauth(transport).refresh(Credential(accessToken: "o", refreshToken: "r"))
		#expect(renewed == Credential(accessToken: "n"))
		#expect(transport.bodyText(transport.requests[0]).contains("grant_type=refresh_token&refresh_token=r"))
		await #expect(throws: HostError.unauthorized) { try await oauth(transport).refresh(Credential(accessToken: "o")) }
	}

	@Test func defaultsPointAtGitLabDotCom() {
		let defaults = GitLabOAuth(transport: StubTransport())
		#expect(defaults.host.host == "gitlab.com")
		#expect(defaults.clientID == ProviderRegistrations.gitlabClientID)
		#expect(defaults.now().timeIntervalSinceNow < 1)
	}
}

@Suite struct AccountSessionTests {
	private let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "a")

	@Test func validTokensAreReturnedWithoutRefreshing() async throws {
		let session = AccountSession(
			stored: StoredAccount(account: account, credential: Credential(accessToken: "t", expiresAt: epoch.addingTimeInterval(3600))),
			store: InMemoryCredentialStore(), now: { epoch }
		) { _ in throw HostError.unauthorized }
		#expect(try await session.accessToken() == "t")
		#expect(await session.account == account)
	}

	@Test func expiredTokensAreRefreshedAndSaved() async throws {
		let store = InMemoryCredentialStore()
		let session = AccountSession(
			stored: StoredAccount(account: account, credential: Credential(accessToken: "old", refreshToken: "r", expiresAt: epoch)),
			store: store, now: { epoch }
		) { _ in Credential(accessToken: "new", refreshToken: "r2", expiresAt: epoch.addingTimeInterval(3600)) }
		#expect(try await session.accessToken() == "new")
		#expect(try store.all().first?.credential.accessToken == "new")
		#expect(try await session.accessToken() == "new")
	}

	@Test func failedRefreshAsksForSignIn() async {
		let session = AccountSession(
			stored: StoredAccount(account: account, credential: Credential(accessToken: "old", refreshToken: "r", expiresAt: epoch)),
			store: InMemoryCredentialStore(), now: { epoch }
		) { _ in throw HostError.signInFailed("no") }
		await #expect(throws: HostError.unauthorized) { try await session.accessToken() }
	}

	@Test func theClockDefaultsToNow() async throws {
		let credential = Credential(accessToken: "t")
		let session = AccountSession(stored: StoredAccount(account: account, credential: credential), store: InMemoryCredentialStore()) { $0 }
		#expect(try await session.accessToken() == "t")
		let store = InMemoryCredentialStore()
		try store.save(StoredAccount(account: account, credential: credential))
		let transport = StubTransport()
		transport.on("user/installations", json: #"{"installations":[]}"#)
		try await MainActor.run {
			let manager = AccountManager(store: store, transport: transport)
			try manager.load()
			return manager.client(for: account)
		}?.repositories()
	}

	@Test func makeClientPicksTheProvider() {
		let transport = StubTransport()
		#expect(makeClient(for: account, transport: transport, token: { "t" }) is GitHubClient)
		let gitlab = Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "a")
		#expect(makeClient(for: gitlab, transport: transport, token: { "t" }) is GitLabClient)
	}
}

@MainActor @Suite struct AccountManagerTests {
	private func manager(_ transport: StubTransport, store: InMemoryCredentialStore = InMemoryCredentialStore()) -> AccountManager {
		AccountManager(store: store, transport: transport, now: { epoch })
	}

	@Test func addingAGitHubTokenLooksUpTheLoginAndPersists() async throws {
		let transport = StubTransport()
		transport.on("GET https://api.github.com/user", json: #"{"login":"dflax"}"#)
		let store = InMemoryCredentialStore()
		let manager = manager(transport, store: store)
		let account = try await manager.add(provider: .github, host: URL(string: "https://github.com")!, credential: Credential(accessToken: "tok"))
		#expect(account.login == "dflax")
		#expect(manager.accounts == [account])
		#expect(try store.all().first?.credential.accessToken == "tok")
		#expect(transport.requests[0].headers["Authorization"] == "Bearer tok")
		// Adding again does not duplicate.
		try await manager.add(provider: .github, host: URL(string: "https://github.com")!, credential: Credential(accessToken: "tok2"))
		#expect(manager.accounts.count == 1)
	}

	@Test func addingAGitLabTokenUsesTheSelfManagedHost() async throws {
		let transport = StubTransport()
		transport.on("GET https://git.example.com/api/v4/user", json: #"{"username":"dan"}"#)
		let account = try await manager(transport).add(provider: .gitlab, host: URL(string: "https://git.example.com")!, credential: Credential(accessToken: "pat"))
		#expect(account.login == "dan")
	}

	@Test func aRejectedTokenIsNotSaved() async throws {
		let transport = StubTransport()
		transport.on("/user", HTTPResponse(status: 401))
		let store = InMemoryCredentialStore()
		let manager = manager(transport, store: store)
		await #expect(throws: HostError.unauthorized) {
			try await manager.add(provider: .github, host: URL(string: "https://github.com")!, credential: Credential(accessToken: "bad"))
		}
		#expect(manager.accounts.isEmpty)
		#expect(try store.all().isEmpty)
	}

	@Test func loadRestoresAccountsAndSignOutRemovesThem() async throws {
		let store = InMemoryCredentialStore()
		let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "dflax")
		try store.save(StoredAccount(account: account, credential: Credential(accessToken: "t")))
		let manager = manager(StubTransport(), store: store)
		try manager.load()
		#expect(manager.accounts == [account])
		#expect(manager.client(for: account) is GitHubClient)
		try manager.signOut(account)
		#expect(manager.accounts.isEmpty)
		#expect(try store.all().isEmpty)
		#expect(manager.client(for: account) == nil)
	}

	@Test func expiredOAuthTokensRefreshThroughTheProvider() async throws {
		let transport = StubTransport()
		transport.on("login/oauth/access_token", json: #"{"access_token":"gh2","expires_in":60}"#)
		transport.on("gitlab.com/oauth/token", json: #"{"access_token":"gl2","expires_in":60}"#)
		transport.on("api.github.com/user/installations", json: #"{"installations":[]}"#)
		transport.on("gitlab.com/api/v4/projects", json: "[]")
		let store = InMemoryCredentialStore()
		let github = Account(provider: .github, host: URL(string: "https://github.com")!, login: "a")
		let gitlab = Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "a")
		for account in [github, gitlab] {
			try store.save(StoredAccount(account: account, credential: Credential(accessToken: "old", refreshToken: "r", expiresAt: epoch)))
		}
		let manager = manager(transport, store: store)
		try manager.load()
		_ = try await manager.client(for: github)?.repositories()
		_ = try await manager.client(for: gitlab)?.repositories()
		#expect(transport.requests(matching: "user/installations").first?.headers["Authorization"] == "Bearer gh2")
		#expect(transport.requests(matching: "api/v4/projects").first?.headers["Authorization"] == "Bearer gl2")
	}
}
