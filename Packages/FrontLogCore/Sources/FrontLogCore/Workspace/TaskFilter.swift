import Foundation

/// Search and filter choices for task lists.
public struct TaskFilter: Equatable, Sendable {
	public var text = ""
	public var labels: Set<String> = []
	public var assignee: String?
	public var priority: String?

	public init(text: String = "", labels: Set<String> = [], assignee: String? = nil, priority: String? = nil) {
		self.text = text
		self.labels = labels
		self.assignee = assignee
		self.priority = priority
	}

	public var isEmpty: Bool { self == TaskFilter() }

	public func matches(_ task: BacklogTask) -> Bool {
		let query = text.trimmingCharacters(in: .whitespaces)
		if !query.isEmpty {
			let haystack = [task.id, task.title, task.description, task.labels.joined(separator: " ")].joined(separator: "\n")
			guard haystack.localizedCaseInsensitiveContains(query) else { return false }
		}
		if !labels.isEmpty, labels.isDisjoint(with: task.labels) { return false }
		if let assignee, !task.assignees.contains(assignee) { return false }
		if let priority, task.priority != priority { return false }
		return true
	}

	/// Every label, assignee and priority in use, for building filter menus.
	public static func choices(in tasks: [BacklogTask]) -> (labels: [String], assignees: [String], priorities: [String]) {
		(
			Set(tasks.flatMap(\.labels)).sorted(),
			Set(tasks.flatMap(\.assignees)).sorted(),
			Set(tasks.compactMap(\.priority)).sorted()
		)
	}
}
