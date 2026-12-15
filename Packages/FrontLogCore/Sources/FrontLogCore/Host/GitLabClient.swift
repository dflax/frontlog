import Foundation

/// GitLab (gitlab.com or self-managed) over REST API v4.
public struct GitLabClient: GitHostClient {
	private let api: URL
	private let rest: RESTSupport

	public init(apiBase: URL, transport: any HTTPTransport, token: @escaping @Sendable () async throws -> String) {
		api = apiBase
		rest = RESTSupport(transport: transport, token: token, defaultHeaders: ["Accept": "application/json"])
	}

	/// Looks up who a token belongs to.
	public static func login(apiBase: URL, transport: any HTTPTransport, token: String) async throws -> String {
		struct User: Decodable { var username: String }
		let client = GitLabClient(apiBase: apiBase, transport: transport, token: { token })
		return try client.rest.decode(User.self, from: try await client.rest.get(url(apiBase, "user"))).username
	}

	public func repositories() async throws -> [Repository] {
		struct Item: Decodable {
			var id: Int
			var path_with_namespace: String
			var default_branch: String?
			var visibility: String?
			var web_url: String?
		}
		var result: [Repository] = []
		let first = url(api, "projects", ["membership": "true", "per_page": "100", "order_by": "path", "sort": "asc", "simple": "true"])
		for page in try await rest.pages(first) {
			result += try rest.decode([Item].self, from: page).map {
				Repository(
					id: String($0.id), fullName: $0.path_with_namespace, defaultBranch: $0.default_branch ?? "main",
					isPrivate: $0.visibility != "public", webURL: $0.web_url.flatMap(URL.init(string:))
				)
			}
		}
		return result
	}

	public func branches(in repository: Repository) async throws -> [Branch] {
		struct Item: Decodable {
			struct Commit: Decodable { var id: String }
			var name: String
			var commit: Commit
		}
		var result: [Branch] = []
		for page in try await rest.pages(url(api, "projects/\(repository.id)/repository/branches", ["per_page": "100"])) {
			result += try rest.decode([Item].self, from: page).map { Branch(name: $0.name, head: $0.commit.id) }
		}
		return result
	}

	public func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] {
		struct Item: Decodable { var id: String; var path: String; var type: String }
		var result: [TreeEntry] = []
		let first = url(api, "projects/\(repository.id)/repository/tree", ["recursive": "true", "per_page": "100", "ref": commit])
		for page in try await rest.pages(first) {
			result += try rest.decode([Item].self, from: page).filter { $0.type == "blob" }.map { TreeEntry(path: $0.path, sha: $0.id) }
		}
		return result
	}

	public func readFile(in repository: Repository, blob: String) async throws -> String {
		try await rest.get(url(api, "projects/\(repository.id)/repository/blobs/\(blob)/raw")).text
	}

	public func commit(
		_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String
	) async throws -> String {
		struct Head: Decodable { struct Commit: Decodable { var id: String }; var commit: Commit }
		struct Action: Encodable { var action: String; var file_path: String; var content: String? }
		struct NewCommit: Encodable { var branch: String; var commit_message: String; var actions: [Action] }
		struct Created: Decodable { var id: String }

		let name = percentEncode(branch)
		let current = try rest.decode(Head.self, from: try await rest.get(url(api, "projects/\(repository.id)/repository/branches/\(name)")))
		guard current.commit.id == expectedHead else { throw HostError.conflict }
		let actions = changes.map { change -> Action in
			switch change {
			case .create(let path, let text): Action(action: "create", file_path: path, content: text)
			case .update(let path, let text): Action(action: "update", file_path: path, content: text)
			case .delete(let path): Action(action: "delete", file_path: path)
			}
		}
		let response = try await rest.send(.json(
			url(api, "projects/\(repository.id)/repository/commits"),
			NewCommit(branch: branch, commit_message: message, actions: actions)
		))
		if response.status == 400, response.text.contains("changed") { throw HostError.conflict }
		try response.requireSuccess()
		return try rest.decode(Created.self, from: response).id
	}
}
