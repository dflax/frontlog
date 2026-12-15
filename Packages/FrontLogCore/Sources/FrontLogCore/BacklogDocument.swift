import Foundation

public enum BacklogFormatError: Error, Equatable, Sendable {
	/// The text does not start with a `---` frontmatter block that is closed by another `---`.
	case missingFrontmatter
}

/// A checklist entry (acceptance criterion or Definition of Done item).
public struct ChecklistItem: Equatable, Sendable {
	public var index: Int
	public var isChecked: Bool
	public var text: String

	public init(index: Int, isChecked: Bool, text: String) {
		self.index = index
		self.isChecked = isChecked
		self.text = text
	}
}

/// A task comment.
public struct TaskComment: Equatable, Sendable {
	public var author: String
	public var created: String
	public var text: String

	public init(author: String, created: String, text: String) {
		self.author = author
		self.created = created
		self.text = text
	}
}

/// The text sections a Backlog.md task or draft file can contain, in the order the CLI writes them.
public enum BacklogSection: CaseIterable, Sendable {
	case description, acceptanceCriteria, definitionOfDone, plan, notes, comments, finalSummary

	var heading: String {
		switch self {
		case .description: "Description"
		case .acceptanceCriteria: "Acceptance Criteria"
		case .definitionOfDone: "Definition of Done"
		case .plan: "Implementation Plan"
		case .notes: "Implementation Notes"
		case .comments: "Comments"
		case .finalSummary: "Final Summary"
		}
	}

	/// The marker name used in `<!-- NAME:BEGIN -->`.
	var marker: String {
		switch self {
		case .description: "SECTION:DESCRIPTION"
		case .acceptanceCriteria: "AC"
		case .definitionOfDone: "DOD"
		case .plan: "SECTION:PLAN"
		case .notes: "SECTION:NOTES"
		case .comments: "COMMENTS"
		case .finalSummary: "SECTION:FINAL_SUMMARY"
		}
	}

	/// Checklists sit directly under their heading. Every other section has a blank line first.
	var hasBlankLineAfterHeading: Bool {
		self != .acceptanceCriteria && self != .definitionOfDone
	}
}

/// A Backlog.md markdown file (task, draft, decision or milestone) split into frontmatter and body.
///
/// The original text is kept, and edits touch only the part being changed, so an unedited
/// document serializes to exactly the text it was parsed from.
public struct BacklogDocument: Equatable, Sendable {
	public var frontmatter: Frontmatter
	var bodyLines: [String]

	public init(parsing text: String) throws {
		var lines = text.components(separatedBy: "\n")
		guard lines.first == "---", let close = lines.dropFirst().firstIndex(of: "---") else {
			throw BacklogFormatError.missingFrontmatter
		}
		frontmatter = Frontmatter(lines: Array(lines[1..<close]))
		lines.removeFirst(close + 1)
		bodyLines = lines
	}

	/// The file text, byte for byte when nothing was edited.
	public var text: String {
		(["---"] + frontmatter.lines + ["---"] + bodyLines).joined(separator: "\n")
	}

	// MARK: Sections

	private func markerRange(_ section: BacklogSection) -> Range<Int>? {
		guard let begin = bodyLines.firstIndex(of: "<!-- \(section.marker):BEGIN -->"),
			let end = bodyLines[begin...].firstIndex(of: "<!-- \(section.marker):END -->")
		else { return nil }
		return begin..<end
	}

	/// The text of a section, or nil when the file has no such section.
	public func text(of section: BacklogSection) -> String? {
		markerRange(section).map { bodyLines[($0.lowerBound + 1)..<$0.upperBound].joined(separator: "\n") }
	}

	/// Replaces the text of a section, adding the section in the CLI's position if it is missing.
	/// Passing an empty string removes the section.
	public mutating func setText(_ value: String, of section: BacklogSection) {
		if value.isEmpty { return removeSection(section) }
		let content = value.components(separatedBy: "\n")
		if let range = markerRange(section) {
			bodyLines.replaceSubrange((range.lowerBound + 1)..<range.upperBound, with: content)
		} else {
			insert(block(for: section, content: content), before: section)
		}
	}

	private func block(for section: BacklogSection, content: [String]) -> [String] {
		let head = section.hasBlankLineAfterHeading ? ["## \(section.heading)", ""] : ["## \(section.heading)"]
		return head + ["<!-- \(section.marker):BEGIN -->"] + content + ["<!-- \(section.marker):END -->"]
	}

	/// Inserts a new section block before the first existing section that follows it in CLI order.
	private mutating func insert(_ block: [String], before section: BacklogSection) {
		let later = BacklogSection.allCases.drop { $0 != section }.dropFirst()
		let lines = bodyLines
		let nextHeading = later.lazy.compactMap { lines.firstIndex(of: "## \($0.heading)") }.first
		if let nextHeading {
			bodyLines.insert(contentsOf: block + [""], at: nextHeading)
			return
		}
		while bodyLines.last == "" { bodyLines.removeLast() }
		bodyLines.append(contentsOf: [""] + block + [""])
	}

	private mutating func removeSection(_ section: BacklogSection) {
		guard let range = markerRange(section), let heading = bodyLines.firstIndex(of: "## \(section.heading)") else { return }
		var end = range.upperBound + 1
		if end < bodyLines.count, bodyLines[end] == "" { end += 1 }
		bodyLines.removeSubrange(heading..<end)
	}

	// MARK: Checklists

	/// The items of the acceptance criteria or Definition of Done checklist.
	public func checklist(_ section: BacklogSection) -> [ChecklistItem] {
		(text(of: section) ?? "").components(separatedBy: "\n").compactMap(Self.parseChecklistLine)
	}

	/// Replaces a checklist, renumbering the items from 1. An empty list removes the section.
	public mutating func setChecklist(_ items: [ChecklistItem], of section: BacklogSection) {
		let lines = items.enumerated().map { "- [\($1.isChecked ? "x" : " ")] #\($0 + 1) \($1.text)" }
		setText(lines.joined(separator: "\n"), of: section)
	}

	private static func parseChecklistLine(_ line: String) -> ChecklistItem? {
		let checked: Bool
		if line.hasPrefix("- [ ] #") { checked = false } else if line.hasPrefix("- [x] #") { checked = true } else { return nil }
		let rest = line.dropFirst(7)
		guard let space = rest.firstIndex(of: " "), let index = Int(rest[..<space]) else { return nil }
		return ChecklistItem(index: index, isChecked: checked, text: String(rest[rest.index(after: space)...]))
	}

	// MARK: Comments

	/// The comments in file order.
	public func comments() -> [TaskComment] {
		let lines = (text(of: .comments) ?? "").components(separatedBy: "\n")
		var result: [TaskComment] = []
		var index = 0
		while index + 3 < lines.count {
			guard lines[index].hasPrefix("author: "), lines[index + 1].hasPrefix("created: "), lines[index + 2] == "", lines[index + 3] == "---" else {
				index += 1
				continue
			}
			var end = index + 4
			while end < lines.count, !(lines[end] == "---" && end > index + 4) { end += 1 }
			let body = lines[(index + 4)..<end].drop { $0 == "" }
			result.append(TaskComment(
				author: String(lines[index].dropFirst(8)),
				created: String(lines[index + 1].dropFirst(9)),
				text: Array(body).reversed().drop { $0 == "" }.reversed().joined(separator: "\n")))
			index = end + 1
		}
		return result
	}

	/// Appends a comment in the format the CLI writes.
	public mutating func appendComment(_ comment: TaskComment) {
		let entry = ["author: \(comment.author)", "created: \(comment.created)", "", "---", ""]
			+ comment.text.components(separatedBy: "\n") + ["", "---"]
		if let range = markerRange(.comments) {
			let existing = range.upperBound > range.lowerBound + 1
			bodyLines.insert(contentsOf: (existing ? [""] : []) + entry, at: range.upperBound)
		} else {
			insert(block(for: .comments, content: entry), before: .comments)
		}
	}
}
