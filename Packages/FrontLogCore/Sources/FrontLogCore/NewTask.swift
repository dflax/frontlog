import Foundation

/// What a person fills in to capture a task or draft.
public struct NewTaskInput: Equatable, Sendable {
	public var title: String
	public var description: String
	public var priority: String?
	public var labels: [String]
	public var assignees: [String]
	public var acceptanceCriteria: [String]

	public init(
		title: String, description: String = "", priority: String? = nil, labels: [String] = [],
		assignees: [String] = [], acceptanceCriteria: [String] = []
	) {
		self.title = title
		self.description = description
		self.priority = priority
		self.labels = labels
		self.assignees = assignees
		self.acceptanceCriteria = acceptanceCriteria
	}
}

/// Reads the numbers already used in file names such as `task-12 - Title.md` or `draft-3 - Idea.md`.
public enum BacklogIDs {
	/// The highest number used by `prefix` across the given repo paths (tasks, drafts, archive, in any branch's tree).
	/// Subtask files such as `task-12.1 - x.md` count towards their parent's number.
	public static func highest(prefix: String, in paths: [String]) -> Int {
		let wanted = prefix.lowercased() + "-"
		var highest = 0
		for path in paths where path.hasSuffix(".md") {
			let name = (path as NSString).lastPathComponent.lowercased()
			guard name.hasPrefix(wanted) else { continue }
			let digits = name.dropFirst(wanted.count).prefix { $0.isNumber }
			if let number = Int(digits) { highest = max(highest, number) }
		}
		return highest
	}
}

extension BacklogTask {
	/// A new task or draft as the CLI would create it. `number` is the numeric part of the ID.
	public static func make(
		_ input: NewTaskInput, number: Int, isDraft: Bool, location: BacklogLocation, createdAt: String, ordinal: Int?
	) throws -> BacklogTask {
		let id = isDraft ? "DRAFT-\(number)" : "\(location.config.taskPrefix.uppercased())-\(number)"
		let status = isDraft ? "Draft" : location.config.defaultStatus
		let directory = isDraft ? location.draftsDirectory : location.tasksDirectory
		let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
		let seed = """
		---
		id: \(id)
		title: \(YAMLScalar.format(title))
		status: \(YAMLScalar.format(status))
		assignee: []
		created_date: \(YAMLScalar.format(createdAt))
		labels: []
		dependencies: []
		---

		"""
		var task = try BacklogTask(path: directory + "/" + BacklogPaths.fileName(id: id, title: title), text: seed)
		task.setAssignees(input.assignees)
		task.setLabels(input.labels)
		task.setPriority(input.priority)
		if let ordinal, !isDraft { task.setOrdinal(ordinal) }
		let description = input.description.trimmingCharacters(in: .whitespacesAndNewlines)
		if !description.isEmpty { task.setDescription(description) }
		if !input.acceptanceCriteria.isEmpty { task.replaceChecklist(.acceptanceCriteria, withLines: input.acceptanceCriteria) }
		return task
	}
}
