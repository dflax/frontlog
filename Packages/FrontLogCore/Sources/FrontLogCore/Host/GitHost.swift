import Foundation

public struct Repository: Codable, Hashable, Identifiable, Sendable {
	/// The host's stable ID for the repo (GitHub numeric ID, GitLab project ID), as text.
	public var id: String
	/// `owner/name` or `group/subgroup/name`.
	public var fullName: String
	public var defaultBranch: String
	public var isPrivate: Bool
	public var webURL: URL?

	public init(id: String, fullName: String, defaultBranch: String, isPrivate: Bool, webURL: URL? = nil) {
		self.id = id
		self.fullName = fullName
		self.defaultBranch = defaultBranch
		self.isPrivate = isPrivate
		self.webURL = webURL
	}
}

public struct Branch: Hashable, Identifiable, Sendable {
	public var id: String { name }
	public var name: String
	/// The commit the branch points at.
	public var head: String

	public init(name: String, head: String) {
		self.name = name
		self.head = head
	}
}

/// A file in a repo's tree.
public struct TreeEntry: Hashable, Sendable {
	public var path: String
	/// The blob ID, used to read the file.
	public var sha: String

	public init(path: String, sha: String) {
		self.path = path
		self.sha = sha
	}
}

public enum FileChange: Equatable, Sendable {
	case create(path: String, text: String)
	case update(path: String, text: String)
	case delete(path: String)
}

/// What Front Log needs from a Git host. GitHub and GitLab implement it with their REST APIs.
public protocol GitHostClient: Sendable {
	/// Repos the signed-in user can open with this app.
	func repositories() async throws -> [Repository]
	func branches(in repository: Repository) async throws -> [Branch]
	/// Every file at a commit.
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry]
	func readFile(in repository: Repository, blob: String) async throws -> String
	/// Commits all changes in one commit on `branch`. Throws `HostError.conflict` if the branch is no longer at
	/// `expectedHead`. Returns the new head commit.
	func commit(
		_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String
	) async throws -> String
}

/// Shared request plumbing for the REST clients.
struct RESTSupport: Sendable {
	let transport: any HTTPTransport
	let token: @Sendable () async throws -> String
	let defaultHeaders: [String: String]

	func send(_ request: HTTPRequest) async throws -> HTTPResponse {
		var request = request
		for (name, value) in defaultHeaders where request.headers[name] == nil { request.headers[name] = value }
		request.headers["Authorization"] = "Bearer \(try await token())"
		return try await transport.send(request)
	}

	func get(_ url: URL, headers: [String: String] = [:]) async throws -> HTTPResponse {
		let response = try await send(HTTPRequest(url: url, headers: headers))
		try response.requireSuccess()
		return response
	}

	/// Follows `Link: rel="next"` headers and returns every page's body.
	func pages(_ first: URL) async throws -> [HTTPResponse] {
		var url: URL? = first
		var result: [HTTPResponse] = []
		while let current = url {
			let response = try await get(current)
			result.append(response)
			url = Self.nextLink(response.headers["link"])
		}
		return result
	}

	static func nextLink(_ header: String?) -> URL? {
		guard let header else { return nil }
		for part in header.split(separator: ",") where part.contains("rel=\"next\"") {
			guard let start = part.firstIndex(of: "<"), let end = part.firstIndex(of: ">"), start < end else { continue }
			return URL(string: String(part[part.index(after: start)..<end]))
		}
		return nil
	}

	func decode<T: Decodable>(_ type: T.Type, from response: HTTPResponse) throws -> T {
		do { return try response.decoded(type) } catch { throw HostError.malformedResponse }
	}
}

func url(_ base: URL, _ path: String, _ query: [String: String] = [:]) -> URL {
	// `path` may already be percent-encoded (GitLab branch names), so it is joined as text.
	let joined = base.absoluteString.hasSuffix("/") ? base.absoluteString + path : base.absoluteString + "/" + path
	var components = URLComponents(string: joined)!
	if !query.isEmpty { components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
	return components.url!
}
