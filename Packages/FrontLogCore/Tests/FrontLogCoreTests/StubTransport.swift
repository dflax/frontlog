import Foundation
@testable import FrontLogCore

/// A fake network. Routes match on "METHOD substring-of-URL"; the first match wins, and a route can answer
/// differently each time it is hit.
final class StubTransport: HTTPTransport, @unchecked Sendable {
	private let lock = NSLock()
	private var routes: [(key: String, responses: [HTTPResponse])] = []
	private(set) var requests: [HTTPRequest] = []

	func on(_ key: String, _ responses: HTTPResponse...) {
		lock.withLock { routes.append((key, responses)) }
	}

	func on(_ key: String, json: String, status: Int = 200, headers: [String: String] = [:]) {
		on(key, HTTPResponse(status: status, data: Data(json.utf8), headers: headers))
	}

	func send(_ request: HTTPRequest) async throws -> HTTPResponse {
		lock.withLock {
			requests.append(request)
			let line = "\(request.method) \(request.url.absoluteString)"
			guard let index = routes.firstIndex(where: { line.contains($0.key) }) else { return HTTPResponse(status: 404) }
			let responses = routes[index].responses
			if responses.count > 1 { routes[index].responses.removeFirst() }
			return responses[0]
		}
	}

	func requests(matching key: String) -> [HTTPRequest] {
		lock.withLock { requests.filter { "\($0.method) \($0.url.absoluteString)".contains(key) } }
	}

	func bodyText(_ request: HTTPRequest) -> String { String(decoding: request.body ?? Data(), as: UTF8.self) }
}
