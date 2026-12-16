import Foundation

/// A repo's Backlog project as read from one branch.
public struct BacklogProject: Sendable {
	public var repository: Repository
	public var branch: Branch
	public var location: BacklogLocation
	/// Active tasks, plus archived tasks that an active task depends on.
	public var tasks: [BacklogTask]
	public var drafts: [BacklogTask]
	/// Files that could not be read or parsed. They are left untouched.
	public var skipped: [String]
	/// Highest task and draft numbers used on this branch, archived ones included.
	public var highestTaskNumber: Int
	public var highestDraftNumber: Int

	public var queries: TaskQueries { TaskQueries(config: location.config, tasks: tasks) }

	/// A task or a draft by ID.
	public func find(_ id: String) -> BacklogTask? {
		tasks.first { $0.id == id } ?? drafts.first { $0.id == id }
	}

	/// Stores a changed or new task in the list it belongs to.
	mutating func store(_ task: BacklogTask) {
		remove(task.id)
		if task.isDraft { drafts.append(task) } else { tasks.append(task) }
	}

	mutating func remove(_ id: String) {
		tasks.removeAll { $0.id == id }
		drafts.removeAll { $0.id == id }
	}
}

public enum BacklogLoader {
	/// Reads the Backlog project at a branch, or returns nil when the repo has none.
	public static func load(
		client: any GitHostClient, repository: Repository, branch: Branch, concurrency: Int = 8
	) async throws -> BacklogProject? {
		let entries = try await client.files(in: repository, at: branch.head)
		var blobs: [String: String] = [:]
		for entry in entries { blobs[entry.path] = entry.sha }

		var configs: [String: String] = [:]
		for candidate in BacklogLocation.configCandidates {
			if let sha = blobs[candidate] { configs[candidate] = try await client.readFile(in: repository, blob: sha) }
		}
		guard let location = BacklogLocation.locate(paths: Set(configs.keys), readFile: { path in configs.filter { $0.key == path }.values.joined() }) else {
			return nil
		}

		let taskFiles = entries.filter { isMarkdown($0.path, in: location.tasksDirectory) }
		let draftFiles = entries.filter { isMarkdown($0.path, in: location.draftsDirectory) }
		let archived = entries.filter { isMarkdown($0.path, in: location.archivedTasksDirectory) }

		let (tasks, skippedTasks) = try await read(taskFiles, client: client, repository: repository, concurrency: concurrency)
		let (drafts, skippedDrafts) = try await read(draftFiles, client: client, repository: repository, concurrency: concurrency)

		// Archived tasks only matter when an active task depends on one, so fetch just those.
		let wanted = Set(tasks.flatMap(\.dependencies).map { $0.lowercased() })
		let needed = archived.filter { wanted.contains(fileID($0.path)) }
		let (archivedTasks, skippedArchived) = try await read(needed, client: client, repository: repository, concurrency: concurrency)

		return BacklogProject(
			repository: repository, branch: branch, location: location,
			tasks: tasks + archivedTasks, drafts: drafts,
			skipped: (skippedTasks + skippedDrafts + skippedArchived).sorted(),
			highestTaskNumber: BacklogIDs.highest(prefix: location.config.taskPrefix, in: entries.map(\.path)),
			highestDraftNumber: BacklogIDs.highest(prefix: "draft", in: entries.map(\.path))
		)
	}

	static func isMarkdown(_ path: String, in directory: String) -> Bool {
		path.hasPrefix(directory + "/") && path.hasSuffix(".md") && !path.dropFirst(directory.count + 1).contains("/")
	}

	/// `task-12 - Title.md` gives `task-12`.
	static func fileID(_ path: String) -> String {
		let name = (path as NSString).lastPathComponent
		return name.components(separatedBy: " - ")[0].lowercased()
	}

	private static func read(
		_ entries: [TreeEntry], client: any GitHostClient, repository: Repository, concurrency: Int
	) async throws -> ([BacklogTask], [String]) {
		var tasks: [BacklogTask] = []
		var skipped: [String] = []
		var iterator = entries.makeIterator()
		try await withThrowingTaskGroup(of: (String, BacklogTask?).self) { group in
			func addNext() {
				guard let entry = iterator.next() else { return }
				group.addTask {
					let text = try await client.readFile(in: repository, blob: entry.sha)
					return (entry.path, try? BacklogTask(path: entry.path, text: text))
				}
			}
			for _ in 0..<max(1, concurrency) { addNext() }
			while let (path, task) = try await group.next() {
				if let task { tasks.append(task) } else { skipped.append(path) }
				addNext()
			}
		}
		return (tasks, skipped)
	}
}
