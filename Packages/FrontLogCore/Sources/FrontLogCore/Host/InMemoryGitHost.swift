import Foundation

/// A Git host held in memory. UI tests and previews run against it so they need no network or sign-in,
/// and it doubles as a reference implementation of `GitHostClient`'s commit rules.
public final class InMemoryGitHost: GitHostClient, @unchecked Sendable {
	private let lock = NSLock()
	private var repositoryList: [Repository] = []
	/// repository ID → branch name → (head, files by path)
	private var branchData: [String: [String: (head: Int, files: [String: String])]] = [:]

	public init() {}

	/// Adds a repo with one branch holding `files`.
	public func add(_ repository: Repository, branch: String? = nil, files: [String: String]) {
		lock.withLock {
			repositoryList.append(repository)
			branchData[repository.id, default: [:]][branch ?? repository.defaultBranch] = (1, files)
		}
	}

	/// Adds another branch with its own files.
	public func addBranch(_ name: String, to repository: Repository, files: [String: String]) {
		lock.withLock { branchData[repository.id, default: [:]][name] = (1, files) }
	}

	/// Files on a branch right now, for assertions.
	public func files(of repository: Repository, branch: String) -> [String: String] {
		lock.withLock { branchData[repository.id]?[branch]?.files ?? [:] }
	}

	/// Moves a branch forward without going through `commit`, to simulate another writer.
	public func simulateOutsideCommit(to repository: Repository, branch: String, path: String, text: String) {
		lock.withLock {
			guard var entry = branchData[repository.id]?[branch] else { return }
			entry.head += 1
			entry.files[path] = text
			branchData[repository.id]?[branch] = entry
		}
	}

	private static func commitID(_ branch: String, _ number: Int) -> String { "\(branch)-\(number)" }

	public func repositories() async throws -> [Repository] { lock.withLock { repositoryList } }

	public func branches(in repository: Repository) async throws -> [Branch] {
		lock.withLock {
			branchData[repository.id, default: [:]].map { Branch(name: $0.key, head: Self.commitID($0.key, $0.value.head)) }
				.sorted { $0.name < $1.name }
		}
	}

	public func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] {
		lock.withLock {
			let files = branchData[repository.id, default: [:]].first { Self.commitID($0.key, $0.value.head) == commit }?.value.files ?? [:]
			return files.map { TreeEntry(path: $0.key, sha: "\($0.key)\u{0}\($0.value)") }.sorted { $0.path < $1.path }
		}
	}

	public func readFile(in repository: Repository, blob: String) async throws -> String {
		guard let split = blob.firstIndex(of: "\u{0}") else { throw HostError.notFound }
		return String(blob[blob.index(after: split)...])
	}

	public func commit(
		_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String
	) async throws -> String {
		try lock.withLock {
			guard var entry = branchData[repository.id]?[branch] else { throw HostError.notFound }
			guard Self.commitID(branch, entry.head) == expectedHead else { throw HostError.conflict }
			for change in changes {
				switch change {
				case .create(let path, let text), .update(let path, let text): entry.files[path] = text
				case .delete(let path): entry.files[path] = nil
				}
			}
			entry.head += 1
			branchData[repository.id]?[branch] = entry
			return Self.commitID(branch, entry.head)
		}
	}
}
