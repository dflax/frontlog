import Foundation

/// A Backlog.md project's configuration (`config.yml`).
public struct BacklogConfig: Equatable, Sendable {
	public var projectName: String
	public var statuses: [String]
	public var defaultStatus: String
	public var taskPrefix: String
	/// Set when the config file lives at the repo root and points at a custom directory.
	public var backlogDirectory: String?

	public init(parsing text: String) {
		let frontmatter = Frontmatter(lines: text.components(separatedBy: "\n"))
		projectName = frontmatter.scalar("project_name") ?? ""
		let configured = frontmatter.list("statuses")
		statuses = configured.isEmpty ? ["To Do", "In Progress", "Done"] : configured
		defaultStatus = frontmatter.scalar("default_status") ?? statuses[0]
		taskPrefix = frontmatter.scalar("task_prefix") ?? "task"
		backlogDirectory = frontmatter.scalar("backlog_directory")
	}

	/// The final status. `backlog cleanup` archives tasks in this status.
	public var finalStatus: String { statuses[statuses.count - 1] }
}

/// Where a repo keeps its Backlog.md project.
public struct BacklogLocation: Equatable, Sendable {
	/// Config file locations, in the order they are tried.
	static let configCandidates = ["backlog/config.yml", ".backlog/config.yml", "backlog.config.yml"]

	/// Repo-relative path of the Backlog directory, such as `backlog`.
	public var directory: String
	public var configPath: String
	public var config: BacklogConfig

	public var tasksDirectory: String { directory + "/tasks" }
	public var archivedTasksDirectory: String { directory + "/archive/tasks" }
	public var draftsDirectory: String { directory + "/drafts" }

	/// Finds the Backlog project among a repo's file paths, or returns nil when there is none.
	/// - Parameter readFile: Reads a repo file by path.
	public static func locate(paths: Set<String>, readFile: (String) throws -> String) rethrows -> BacklogLocation? {
		for candidate in configCandidates where paths.contains(candidate) {
			let config = BacklogConfig(parsing: try readFile(candidate))
			let isRoot = !candidate.hasSuffix("/config.yml")
			let directory = isRoot ? (config.backlogDirectory ?? "backlog") : String(candidate.dropLast("/config.yml".count))
			return BacklogLocation(directory: directory, configPath: candidate, config: config)
		}
		return nil
	}
}
