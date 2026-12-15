import Foundation

/// A network request, independent of URLSession so tests can stub the network.
public struct HTTPRequest: Sendable, Equatable {
	public var url: URL
	public var method: String
	public var headers: [String: String]
	public var body: Data?

	public init(url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil) {
		self.url = url
		self.method = method
		self.headers = headers
		self.body = body
	}

	/// A POST with a form-encoded body.
	public static func form(_ url: URL, _ fields: [(String, String)], headers: [String: String] = [:]) -> HTTPRequest {
		var all = headers
		all["Content-Type"] = "application/x-www-form-urlencoded"
		return HTTPRequest(url: url, method: "POST", headers: all, body: Data(formEncode(fields).utf8))
	}

	/// A request with a JSON body.
	public static func json(_ url: URL, method: String = "POST", _ body: any Encodable, headers: [String: String] = [:]) throws -> HTTPRequest {
		var all = headers
		all["Content-Type"] = "application/json"
		return HTTPRequest(url: url, method: method, headers: all, body: try JSONEncoder().encode(body))
	}
}

public struct HTTPResponse: Sendable, Equatable {
	public var status: Int
	public var data: Data
	/// Header names are lowercased.
	public var headers: [String: String]

	public init(status: Int, data: Data = Data(), headers: [String: String] = [:]) {
		self.status = status
		self.data = data
		self.headers = headers
	}

	public var isSuccess: Bool { (200..<300).contains(status) }
	public var text: String { String(decoding: data, as: UTF8.self) }

	public func decoded<T: Decodable>(_ type: T.Type) throws -> T {
		try JSONDecoder().decode(type, from: data)
	}
}

public protocol HTTPTransport: Sendable {
	func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// The real network.
public struct URLSessionTransport: HTTPTransport {
	private let session: URLSession

	public init(session: URLSession = .shared) {
		self.session = session
	}

	public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
		var urlRequest = URLRequest(url: request.url)
		urlRequest.httpMethod = request.method
		urlRequest.httpBody = request.body
		for (name, value) in request.headers { urlRequest.setValue(value, forHTTPHeaderField: name) }
		let (data, response) = try await session.data(for: urlRequest)
		guard let http = response as? HTTPURLResponse else { throw HostError.malformedResponse }
		var headers: [String: String] = [:]
		for (key, value) in http.allHeaderFields {
			headers[String(describing: key).lowercased()] = String(describing: value)
		}
		return HTTPResponse(status: http.statusCode, data: data, headers: headers)
	}
}

/// Percent-encodes everything except unreserved characters (RFC 3986).
func percentEncode(_ text: String) -> String {
	let unreserved = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~".utf8)
	return text.utf8.map { unreserved.contains($0) ? String(UnicodeScalar($0)) : String(format: "%%%02X", $0) }.joined()
}

/// Encodes form fields.
func formEncode(_ fields: [(String, String)]) -> String {
	fields.map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }.joined(separator: "&")
}

/// Everything that can go wrong talking to a Git host.
public enum HostError: Error, Equatable, Sendable {
	/// The token was rejected. Sign in again.
	case unauthorized
	/// The branch moved or the file changed since it was read.
	case conflict
	case notFound
	case rateLimited
	case http(status: Int, message: String)
	case malformedResponse
	/// Sign-in did not complete (denied, expired or cancelled).
	case signInFailed(String)
}

extension HTTPResponse {
	/// Throws the matching `HostError` unless the response succeeded.
	func requireSuccess() throws {
		guard !isSuccess else { return }
		switch status {
		case 401: throw HostError.unauthorized
		case 404: throw HostError.notFound
		case 409: throw HostError.conflict
		case 429: throw HostError.rateLimited
		case 403 where headers["x-ratelimit-remaining"] == "0": throw HostError.rateLimited
		default: throw HostError.http(status: status, message: String(text.prefix(300)))
		}
	}
}
