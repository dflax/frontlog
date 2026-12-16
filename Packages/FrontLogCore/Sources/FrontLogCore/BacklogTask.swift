import Foundation

/// A task or draft, backed by its markdown file.
public struct BacklogTask: Equatable, Sendable {
	public private(set) var document: BacklogDocument
	/// Repo-relative path of the file.
	public private(set) var path: String

	public init(path: String, text: String) throws {
		self.path = path
		document = try BacklogDocument(parsing: text)
	}

	/// The file text to commit.
	public var fileText: String { document.text }

	// MARK: Frontmatter fields

	public var id: String { document.frontmatter.scalar("id") ?? "" }
	public var isDraft: Bool { id.uppercased().hasPrefix("DRAFT-") }
	public var isArchived: Bool { path.contains("/archive/") }
	public var status: String { document.frontmatter.scalar("status") ?? "" }
	public var assignees: [String] { document.frontmatter.list("assignee") }
	public var labels: [String] { document.frontmatter.list("labels") }
	public var dependencies: [String] { document.frontmatter.list("dependencies") }
	public var references: [String] { document.frontmatter.list("references") }
	public var documentation: [String] { document.frontmatter.list("documentation") }
	public var priority: String? { document.frontmatter.scalar("priority") }
	public var type: String? { document.frontmatter.scalar("type") }
	public var milestone: String? { document.frontmatter.scalar("milestone") }
	public var dueDate: String? { document.frontmatter.scalar("due_date") }
	public var parentID: String? { document.frontmatter.scalar("parent_task_id") }
	public var createdDate: String? { document.frontmatter.scalar("created_date") }
	public var updatedDate: String? { document.frontmatter.scalar("updated_date") }
	public var ordinal: Int? { document.frontmatter.scalar("ordinal").flatMap { Int($0) } }

	public var title: String { document.frontmatter.scalar("title") ?? "" }

	/// The numeric parts of the ID (`TASK-12.3` gives `[12, 3]`), used to sort tasks naturally.
	public var idNumbers: [Int] {
		id.split(separator: "-").last.map { $0.split(separator: ".").compactMap { Int($0) } } ?? []
	}

	// MARK: Sections

	public var description: String { document.text(of: .description) ?? "" }
	public var plan: String { document.text(of: .plan) ?? "" }
	public var notes: String { document.text(of: .notes) ?? "" }
	public var finalSummary: String { document.text(of: .finalSummary) ?? "" }
	public var acceptanceCriteria: [ChecklistItem] { document.checklist(.acceptanceCriteria) }
	public var definitionOfDone: [ChecklistItem] { document.checklist(.definitionOfDone) }
	public var comments: [TaskComment] { document.comments() }

	// MARK: Edits

	/// Renames the task. The file name follows the title, as the CLI does.
	public mutating func setTitle(_ value: String) {
		document.frontmatter.setScalar("title", value)
		path = BacklogPaths.renamed(path, id: id, title: value)
	}

	public mutating func setStatus(_ value: String) { document.frontmatter.setScalar("status", value) }
	public mutating func setAssignees(_ value: [String]) { document.frontmatter.setList("assignee", value) }
	public mutating func setLabels(_ value: [String]) { document.frontmatter.setList("labels", value) }
	public mutating func setDependencies(_ value: [String]) { document.frontmatter.setList("dependencies", value) }
	public mutating func setPriority(_ value: String?) { document.frontmatter.setScalar("priority", value) }
	public mutating func setType(_ value: String?) { document.frontmatter.setScalar("type", value) }
	public mutating func setMilestone(_ value: String?) { document.frontmatter.setScalar("milestone", value) }
	public mutating func setDueDate(_ value: String?) { document.frontmatter.setScalar("due_date", value) }
	public mutating func setDescription(_ value: String) { document.setText(value, of: .description) }
	public mutating func setPlan(_ value: String) { document.setText(value, of: .plan) }
	public mutating func setNotes(_ value: String) { document.setText(value, of: .notes) }
	public mutating func setFinalSummary(_ value: String) { document.setText(value, of: .finalSummary) }
	public mutating func setAcceptanceCriteria(_ value: [ChecklistItem]) { document.setChecklist(value, of: .acceptanceCriteria) }
	public mutating func setDefinitionOfDone(_ value: [ChecklistItem]) { document.setChecklist(value, of: .definitionOfDone) }

	/// Checks or unchecks one item by its 1-based number. Returns false when there is no such item.
	@discardableResult
	public mutating func setChecked(_ checked: Bool, item number: Int, in section: BacklogSection) -> Bool {
		var items = document.checklist(section)
		guard let position = items.firstIndex(where: { $0.index == number }) else { return false }
		items[position].isChecked = checked
		document.setChecklist(items, of: section)
		return true
	}

	/// Replaces a checklist with one item per line. A line whose text matches an existing item keeps its
	/// checked state; new or reworded lines start unchecked. Blank lines are dropped.
	public mutating func replaceChecklist(_ section: BacklogSection, withLines lines: [String]) {
		var remaining = document.checklist(section)
		let items = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.enumerated().map { offset, text in
			var checked = false
			if let match = remaining.firstIndex(where: { $0.text == text }) {
				checked = remaining.remove(at: match).isChecked
			}
			return ChecklistItem(index: offset + 1, isChecked: checked, text: text)
		}
		document.setChecklist(items, of: section)
	}

	public mutating func addComment(author: String, text: String, at timestamp: String) {
		document.appendComment(TaskComment(author: author, created: timestamp, text: text))
	}

	/// Records a modification time, as the CLI does on every edit.
	public mutating func touch(_ timestamp: String) { document.frontmatter.setScalar("updated_date", timestamp) }

	public mutating func setOrdinal(_ value: Int) { document.frontmatter.setInteger("ordinal", value) }

	/// Turns a draft into a task with a new ID, the default status, and a file in the tasks directory.
	public mutating func promote(number: Int, location: BacklogLocation) {
		let newID = "\(location.config.taskPrefix.uppercased())-\(number)"
		document.frontmatter.setScalar("id", newID)
		setStatus(location.config.defaultStatus)
		path = location.tasksDirectory + "/" + BacklogPaths.fileName(id: newID, title: title)
	}

	/// Moves the file to another repo path (for example into the archive) without changing its content.
	public mutating func move(to newPath: String) { path = newPath }
}

/// File naming rules of Backlog.md.
public enum BacklogPaths {
	/// The file name the CLI gives a task: `task-12 - Short-title.md`.
	public static func fileName(id: String, title: String) -> String {
		let kept = title.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || " ._-".unicodeScalars.contains($0) }
		let slug = String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: "-")
		return "\(id.lowercased()) - \(slug).md"
	}

	/// The same directory with the file name for a new title.
	static func renamed(_ path: String, id: String, title: String) -> String {
		let directory = path.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
		return directory + "/" + fileName(id: id, title: title)
	}
}
