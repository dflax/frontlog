import CryptoKit
import Foundation

/// The JSON that both GitHub and GitLab return from their token endpoints.
struct TokenResponse: Decodable {
	var access_token: String?
	var refresh_token: String?
	var expires_in: Int?
	var error: String?
	var error_description: String?
	var interval: Int?

	func credential(now: Date) throws -> Credential {
		guard let access_token else {
			throw HostError.signInFailed(error_description ?? error ?? "No token returned")
		}
		return Credential(
			accessToken: access_token,
			refreshToken: refresh_token,
			expiresAt: expires_in.map { now.addingTimeInterval(TimeInterval($0)) }
		)
	}
}

/// What the user must do to finish a device-flow sign-in.
public struct DeviceCode: Equatable, Sendable {
	public var deviceCode: String
	public var userCode: String
	public var verificationURI: URL
	public var interval: Int
}

/// GitHub's device flow, which needs no client secret and no redirect.
public struct GitHubDeviceFlow: Sendable {
	let transport: any HTTPTransport
	let clientID: String
	let now: @Sendable () -> Date
	let sleep: @Sendable (Duration) async throws -> Void

	public init(
		transport: any HTTPTransport,
		clientID: String = ProviderRegistrations.githubClientID,
		now: @escaping @Sendable () -> Date = { Date() },
		sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
	) {
		self.transport = transport
		self.clientID = clientID
		self.now = now
		self.sleep = sleep
	}

	private struct CodeResponse: Decodable {
		var device_code: String?
		var user_code: String?
		var verification_uri: String?
		var interval: Int?
		var error: String?
		var error_description: String?
	}

	public func start() async throws -> DeviceCode {
		var request = HTTPRequest.form(ProviderRegistrations.githubDeviceCodeURL, [("client_id", clientID), ("scope", ProviderRegistrations.githubScopes)])
		request.headers["Accept"] = "application/json"
		let response = try await transport.send(request)
		try response.requireSuccess()
		let body = try response.decoded(CodeResponse.self)
		guard let deviceCode = body.device_code, let userCode = body.user_code,
			let uri = body.verification_uri.flatMap(URL.init(string:)) else {
			throw HostError.signInFailed(body.error_description ?? body.error ?? "GitHub did not return a device code")
		}
		return DeviceCode(deviceCode: deviceCode, userCode: userCode, verificationURI: uri, interval: body.interval ?? 5)
	}

	/// Polls until the user approves, denies or the code expires.
	public func waitForToken(_ code: DeviceCode) async throws -> Credential {
		try await poll(code, interval: code.interval)
	}

	private func poll(_ code: DeviceCode, interval: Int) async throws -> Credential {
		try await sleep(.seconds(interval))
		var request = HTTPRequest.form(ProviderRegistrations.githubTokenURL, [
			("client_id", clientID),
			("device_code", code.deviceCode),
			("grant_type", "urn:ietf:params:oauth:grant-type:device_code"),
		])
		request.headers["Accept"] = "application/json"
		let response = try await transport.send(request)
		try response.requireSuccess()
		let body = try response.decoded(TokenResponse.self)
		guard let error = body.error else { return try body.credential(now: now()) }
		switch error {
		case "authorization_pending": return try await poll(code, interval: interval)
		case "slow_down": return try await poll(code, interval: body.interval ?? interval + 5)
		case "expired_token": throw HostError.signInFailed("The code expired. Start again.")
		case "access_denied": throw HostError.signInFailed("Sign-in was denied.")
		default: throw HostError.signInFailed(body.error_description ?? error)
		}
	}

	/// Exchanges a refresh token. GitHub documents this for apps with a client secret; for a device-flow app
	/// it is unproven, so callers must fall back to signing in again when this throws.
	public func refresh(_ credential: Credential) async throws -> Credential {
		guard let refreshToken = credential.refreshToken else { throw HostError.unauthorized }
		var request = HTTPRequest.form(ProviderRegistrations.githubTokenURL, [
			("client_id", clientID),
			("grant_type", "refresh_token"),
			("refresh_token", refreshToken),
		])
		request.headers["Accept"] = "application/json"
		let response = try await transport.send(request)
		try response.requireSuccess()
		return try response.decoded(TokenResponse.self).credential(now: now())
	}
}

/// A PKCE verifier and its challenge (RFC 7636).
public struct PKCE: Equatable, Sendable {
	public var verifier: String
	public var challenge: String

	public init(verifier: String) {
		self.verifier = verifier
		challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncoded
	}

	public static func generate() -> PKCE {
		var generator = SystemRandomNumberGenerator()
		let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
		return PKCE(verifier: Data(bytes).base64URLEncoded)
	}
}

extension Data {
	var base64URLEncoded: String {
		base64EncodedString().replacingOccurrences(of: "+", with: "-")
			.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
	}
}

/// GitLab's authorization-code flow with PKCE. The app opens `authorizationURL` in a browser sheet and
/// hands the callback URL back to `exchange`.
public struct GitLabOAuth: Sendable {
	let transport: any HTTPTransport
	let clientID: String
	let redirectURI: String
	let host: URL
	let now: @Sendable () -> Date

	public init(
		transport: any HTTPTransport,
		host: URL = URL(string: "https://gitlab.com")!,
		clientID: String = ProviderRegistrations.gitlabClientID,
		redirectURI: String = ProviderRegistrations.gitlabRedirectURI,
		now: @escaping @Sendable () -> Date = { Date() }
	) {
		self.transport = transport
		self.host = host
		self.clientID = clientID
		self.redirectURI = redirectURI
		self.now = now
	}

	public func authorizationURL(state: String, pkce: PKCE) -> URL {
		var components = URLComponents(url: host.appending(path: "oauth/authorize"), resolvingAgainstBaseURL: false)!
		components.queryItems = [
			URLQueryItem(name: "client_id", value: clientID),
			URLQueryItem(name: "redirect_uri", value: redirectURI),
			URLQueryItem(name: "response_type", value: "code"),
			URLQueryItem(name: "scope", value: ProviderRegistrations.gitlabScopes),
			URLQueryItem(name: "state", value: state),
			URLQueryItem(name: "code_challenge", value: pkce.challenge),
			URLQueryItem(name: "code_challenge_method", value: "S256"),
		]
		return components.url!
	}

	public func exchange(callback: URL, expectedState: String, pkce: PKCE) async throws -> Credential {
		let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
		func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
		if let error = value("error") { throw HostError.signInFailed(value("error_description") ?? error) }
		guard value("state") == expectedState, let code = value("code") else {
			throw HostError.signInFailed("The sign-in response did not match the request.")
		}
		return try await token([
			("client_id", clientID), ("grant_type", "authorization_code"), ("code", code),
			("redirect_uri", redirectURI), ("code_verifier", pkce.verifier),
		])
	}

	public func refresh(_ credential: Credential) async throws -> Credential {
		guard let refreshToken = credential.refreshToken else { throw HostError.unauthorized }
		return try await token([
			("client_id", clientID), ("grant_type", "refresh_token"),
			("refresh_token", refreshToken), ("redirect_uri", redirectURI),
		])
	}

	private func token(_ fields: [(String, String)]) async throws -> Credential {
		var request = HTTPRequest.form(host.appending(path: "oauth/token"), fields)
		request.headers["Accept"] = "application/json"
		let response = try await transport.send(request)
		guard response.isSuccess else {
			let body = try? response.decoded(TokenResponse.self)
			throw HostError.signInFailed(body?.error_description ?? "GitLab rejected the sign-in (\(response.status)).")
		}
		return try response.decoded(TokenResponse.self).credential(now: now())
	}
}
