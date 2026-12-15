import Foundation

/// GitHub (or GitHub Enterprise Server) over the REST API. A GitHub App's user token only reaches repos where
/// the app is installed, so repos come from the user's installations.
public struct GitHubClient: GitHostClient {
	private let api: URL
	private let rest: RESTSupport

	public init(apiBase: URL, transport: any HTTPTransport, token: @escaping @Sendable () async throws -> String) {
		api = apiBase
		rest = RESTSupport(
			transport: transport,
			token: token,
			defaultHeaders: ["Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"]
		)
	}

	/// Looks up who a token belongs to.
	public static func login(apiBase: URL, transport: any HTTPTransport, token: String) async throws -> String {
		struct User: Decodable { var login: String }
		let client = GitHubClient(apiBase: apiBase, transport: transport, token: { token })
		let response = try await client.rest.get(url(apiBase, "user"))
		return try client.rest.decode(User.self, from: response).login
	}

	private struct Installations: Decodable {
		struct Item: Decodable { var id: Int }
		var installations: [Item]
	}

	private struct Repositories: Decodable {
		struct Item: Decodable {
			var id: Int
			var full_name: String
			var default_branch: String
			var `private`: Bool
			var html_url: String?
		}
		var repositories: [Item]
	}

	public func repositories() async throws -> [Repository] {
		var installations: [Int] = []
		for page in try await rest.pages(url(api, "user/installations", ["per_page": "100"])) {
			installations += try rest.decode(Installations.self, from: page).installations.map(\.id)
		}
		var result: [Repository] = []
		for installation in installations {
			for page in try await rest.pages(url(api, "user/installations/\(installation)/repositories", ["per_page": "100"])) {
				result += try rest.decode(Repositories.self, from: page).repositories.map {
					Repository(
						id: String($0.id), fullName: $0.full_name, defaultBranch: $0.default_branch,
						isPrivate: $0.private, webURL: $0.html_url.flatMap(URL.init(string:))
					)
				}
			}
		}
		return result.sorted { $0.fullName.localizedCaseInsensitiveCompare($1.fullName) == .orderedAscending }
	}

	public func branches(in repository: Repository) async throws -> [Branch] {
		struct Item: Decodable {
			struct Commit: Decodable { var sha: String }
			var name: String
			var commit: Commit
		}
		var result: [Branch] = []
		for page in try await rest.pages(url(api, "repos/\(repository.fullName)/branches", ["per_page": "100"])) {
			result += try rest.decode([Item].self, from: page).map { Branch(name: $0.name, head: $0.commit.sha) }
		}
		return result
	}

	public func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] {
		struct Tree: Decodable {
			struct Item: Decodable { var path: String; var type: String; var sha: String }
			var tree: [Item]
		}
		let response = try await rest.get(url(api, "repos/\(repository.fullName)/git/trees/\(commit)", ["recursive": "1"]))
		return try rest.decode(Tree.self, from: response).tree.filter { $0.type == "blob" }.map { TreeEntry(path: $0.path, sha: $0.sha) }
	}

	public func readFile(in repository: Repository, blob: String) async throws -> String {
		let response = try await rest.get(
			url(api, "repos/\(repository.fullName)/git/blobs/\(blob)"),
			headers: ["Accept": "application/vnd.github.raw+json"]
		)
		return response.text
	}

	public func commit(
		_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String
	) async throws -> String {
		struct Ref: Decodable { struct Object: Decodable { var sha: String }; var object: Object }
		struct Commit: Decodable { struct Tree: Decodable { var sha: String }; var sha: String; var tree: Tree }
		struct TreeItem: Encodable {
			var path: String
			var mode = "100644"
			var type = "blob"
			var content: String?
			// Encoded explicitly so a delete sends `"sha": null`.
			var sha: String?
			enum CodingKeys: String, CodingKey { case path, mode, type, content, sha }
			func encode(to encoder: any Encoder) throws {
				var container = encoder.container(keyedBy: CodingKeys.self)
				try container.encode(path, forKey: .path)
				try container.encode(mode, forKey: .mode)
				try container.encode(type, forKey: .type)
				if let content { try container.encode(content, forKey: .content) } else { try container.encodeNil(forKey: .sha) }
			}
		}
		struct NewTree: Encodable { var base_tree: String; var tree: [TreeItem] }
		struct NewCommit: Encodable { var message: String; var tree: String; var parents: [String] }
		struct UpdateRef: Encodable { var sha: String; var force = false }

		let repo = "repos/\(repository.fullName)"
		let head = try rest.decode(Ref.self, from: try await rest.get(url(api, "\(repo)/git/ref/heads/\(branch)"))).object.sha
		guard head == expectedHead else { throw HostError.conflict }
		let baseTree = try rest.decode(Commit.self, from: try await rest.get(url(api, "\(repo)/git/commits/\(head)"))).tree.sha

		let items = changes.map { change -> TreeItem in
			switch change {
			case .create(let path, let text), .update(let path, let text): TreeItem(path: path, content: text)
			case .delete(let path): TreeItem(path: path)
			}
		}
		let tree = try await rest.send(.json(url(api, "\(repo)/git/trees"), NewTree(base_tree: baseTree, tree: items)))
		try tree.requireSuccess()
		let treeSHA = try rest.decode(Ref.Object.self, from: tree).sha
		let created = try await rest.send(.json(url(api, "\(repo)/git/commits"), NewCommit(message: message, tree: treeSHA, parents: [head])))
		try created.requireSuccess()
		let commitSHA = try rest.decode(Ref.Object.self, from: created).sha
		let moved = try await rest.send(.json(url(api, "\(repo)/git/refs/heads/\(branch)"), method: "PATCH", UpdateRef(sha: commitSHA)))
		if moved.status == 422 { throw HostError.conflict }
		try moved.requireSuccess()
		return commitSHA
	}
}
