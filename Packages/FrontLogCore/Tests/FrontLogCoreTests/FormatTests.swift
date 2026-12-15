import Foundation
import Testing
@testable import FrontLogCore

@Suite("YAML scalars")
struct YAMLScalarTests {
	@Test("parses plain, single-quoted and double-quoted values")
	func parse() {
		#expect(YAMLScalar.parse("  To Do ") == "To Do")
		#expect(YAMLScalar.parse("'it''s'") == "it's")
		#expect(YAMLScalar.parse("\"a \\\"b\\\" \\\\\"") == "a \"b\" \\")
		#expect(YAMLScalar.parse("'") == "'")
	}

	@Test("quotes like the CLI does", arguments: [
		("To Do", "To Do"), ("TASK-1.2", "TASK-1.2"), ("high", "high"), ("@a", "'@a'"),
		("2026-12-15T14:03:07Z", "'2026-12-15T14:03:07Z'"), ("a: b", "'a: b'"), ("it's", "'it''s'"),
		("true", "'true'"), ("", "''"), ("docs/a.md", "docs/a.md"), ("trail ", "'trail '"), ("3D", "'3D'"),
	])
	func format(value: String, expected: String) {
		#expect(YAMLScalar.format(value) == expected)
		#expect(YAMLScalar.parse(YAMLScalar.format(value)) == value)
	}
}

@Suite("Frontmatter")
struct FrontmatterTests {
	@Test("reads scalars and block or inline lists")
	func read() {
		let fm = Frontmatter(lines: ["id: TASK-1", "assignee:", "  - '@a'", "  - '@b'", "labels: []", "statuses: [\"To Do\", Done]", "empty:", "x: [ ]"])
		#expect(fm.scalar("id") == "TASK-1")
		#expect(fm.scalar("missing") == nil)
		#expect(fm.scalar("empty") == nil)
		#expect(fm.scalar("labels") == nil)
		#expect(fm.list("assignee") == ["@a", "@b"])
		#expect(fm.list("labels").isEmpty)
		#expect(fm.list("statuses") == ["To Do", "Done"])
		#expect(fm.list("x").isEmpty)
		#expect(fm.list("missing").isEmpty)
	}

	@Test("keeps lines before the first key and comments")
	func leading() {
		let fm = Frontmatter(lines: ["# note", "id: 1", "# trailing"])
		#expect(fm.lines == ["# note", "id: 1", "# trailing"])
	}

	@Test("sets values in place and inserts new keys in CLI order")
	func edit() {
		var fm = Frontmatter(lines: ["id: TASK-1", "title: A", "labels: []", "future_key: keep", "  - nested", "ordinal: 1000"])
		fm.setScalar("title", "B: c")
		fm.setList("labels", ["x", "y z"])
		fm.setScalar("priority", "high")
		fm.setScalar("status", "Done")
		fm.setInteger("ordinal", 2000)
		fm.setList("dependencies", [])
		fm.setScalar("zzz", "last")
		#expect(fm.lines == [
			"id: TASK-1", "title: 'B: c'", "status: Done", "labels:", "  - x", "  - y z", "dependencies: []",
			"priority: high", "future_key: keep", "  - nested", "ordinal: 2000", "zzz: last",
		])
		fm.setScalar("priority", nil)
		fm.remove("zzz")
		#expect(fm.scalar("priority") == nil)
		#expect(fm.scalar("zzz") == nil)
	}
}

@Suite("Documents")
struct DocumentTests {
	@Test("rejects text without a closed frontmatter block")
	func invalid() {
		#expect(throws: BacklogFormatError.missingFrontmatter) { try BacklogDocument(parsing: "no frontmatter") }
		#expect(throws: BacklogFormatError.missingFrontmatter) { try BacklogDocument(parsing: "---\nid: 1\n") }
	}

	@Test("serializes unedited CLI files byte for byte", arguments: ["rich.md", "sub.md", "empty.md", "real-task.md"])
	func roundTrip(name: String) throws {
		let text = try Fixtures.text(name)
		#expect(try BacklogDocument(parsing: text).text == text)
	}

	@Test("reads every section of a rich task")
	func sections() throws {
		let task = try Fixtures.task("rich.md")
		#expect(task.id == "TASK-1")
		#expect(task.title == "Rich: \"quoted\" title: with colon")
		#expect(task.status == "In Progress")
		#expect(task.assignees == ["@a", "@b"])
		#expect(task.labels == ["x", "y z"])
		#expect(task.milestone == "m-0")
		#expect(task.dueDate == "2027-01-02")
		#expect(task.references == ["https://x.y/z"])
		#expect(task.documentation == ["docs/a.md"])
		#expect(task.priority == "medium")
		#expect(task.type == "bug")
		#expect(task.ordinal == 1000)
		#expect(task.description == "Line one\n\nLine two")
		#expect(task.plan == "1. a\n2. b")
		#expect(task.notes == "n1\n\nn2")
		#expect(task.finalSummary == "fs")
		#expect(task.acceptanceCriteria == [
			ChecklistItem(index: 1, isChecked: false, text: "first"),
			ChecklistItem(index: 2, isChecked: true, text: "second, with comma"),
		])
		#expect(task.definitionOfDone == [ChecklistItem(index: 1, isChecked: false, text: "d1")])
		#expect(task.comments == [
			TaskComment(author: "@z", created: "2026-12-15T14:03:07Z", text: "c1"),
			TaskComment(author: "@z", created: "2026-12-15T14:03:07Z", text: "c2"),
		])
		#expect(task.createdDate == "2026-12-15T14:03:07Z")
		#expect(task.updatedDate == "2026-12-15T14:03:07Z")
		#expect(!task.isDraft && !task.isArchived)
	}

	@Test("reads subtasks and empty tasks")
	func subtask() throws {
		let sub = try Fixtures.task("sub.md")
		#expect(sub.parentID == "TASK-1")
		#expect(sub.dependencies == ["TASK-1"])
		#expect(sub.idNumbers == [1, 1])
		#expect(sub.description.isEmpty && sub.acceptanceCriteria.isEmpty && sub.comments.isEmpty)
		#expect(sub.document.text(of: .plan) == nil)
	}

	@Test("a changed field changes only that field")
	func surgicalEdit() throws {
		var task = try Fixtures.task("rich.md")
		let before = task.fileText
		task.setStatus("Done")
		let after = task.fileText
		#expect(after == before.replacingOccurrences(of: "status: In Progress", with: "status: Done"))
	}

	@Test("adds missing sections in CLI order")
	func addSections() throws {
		var task = try Fixtures.task("empty.md")
		task.setDescription("Why")
		task.setNotes("N")
		task.setAcceptanceCriteria([ChecklistItem(index: 9, isChecked: false, text: "a")])
		task.setPlan("P")
		task.addComment(author: "@me", text: "hello\nthere", at: "2026-12-16T00:00:00Z")
		task.setFinalSummary("F")
		task.setDefinitionOfDone([ChecklistItem(index: 1, isChecked: true, text: "d")])
		let expected = """
		---
		id: TASK-2
		title: Empty
		status: To Do
		assignee: []
		created_date: '2026-12-15T14:03:07Z'
		labels: []
		dependencies: []
		ordinal: 3000
		---

		## Description

		<!-- SECTION:DESCRIPTION:BEGIN -->
		Why
		<!-- SECTION:DESCRIPTION:END -->

		## Acceptance Criteria
		<!-- AC:BEGIN -->
		- [ ] #1 a
		<!-- AC:END -->

		## Definition of Done
		<!-- DOD:BEGIN -->
		- [x] #1 d
		<!-- DOD:END -->

		## Implementation Plan

		<!-- SECTION:PLAN:BEGIN -->
		P
		<!-- SECTION:PLAN:END -->

		## Implementation Notes

		<!-- SECTION:NOTES:BEGIN -->
		N
		<!-- SECTION:NOTES:END -->

		## Comments

		<!-- COMMENTS:BEGIN -->
		author: @me
		created: 2026-12-16T00:00:00Z

		---

		hello
		there

		---
		<!-- COMMENTS:END -->

		## Final Summary

		<!-- SECTION:FINAL_SUMMARY:BEGIN -->
		F
		<!-- SECTION:FINAL_SUMMARY:END -->

		"""
		#expect(task.fileText == expected)
		#expect(task.comments.map(\.text) == ["hello\nthere"])
	}

	@Test("appends to existing comments and removes sections")
	func commentsAndRemoval() throws {
		var task = try Fixtures.task("rich.md")
		task.addComment(author: "@b", text: "c3", at: "2027-01-01T00:00:00Z")
		#expect(task.comments.map(\.text) == ["c1", "c2", "c3"])
		task.setDescription("")
		task.setDefinitionOfDone([])
		task.setNotes("")
		task.setNotes("")
		#expect(task.description.isEmpty && task.definitionOfDone.isEmpty && task.notes.isEmpty)
		#expect(task.plan == "1. a\n2. b")
		#expect(!task.fileText.contains("## Description"))
	}

	@Test("checks and unchecks items by number")
	func checking() throws {
		var task = try Fixtures.task("rich.md")
		let first = task.setChecked(true, item: 1, in: .acceptanceCriteria)
		let second = task.setChecked(false, item: 2, in: .acceptanceCriteria)
		let missing = task.setChecked(true, item: 7, in: .acceptanceCriteria)
		#expect(first && second && !missing)
		#expect(task.acceptanceCriteria.map(\.isChecked) == [true, false])
	}

	@Test("sets every editable field")
	func fields() throws {
		var task = try Fixtures.task("sub.md", path: "backlog/tasks/task-1.1 - Sub.md")
		task.setAssignees(["@x"]); task.setLabels(["l"]); task.setDependencies([])
		task.setPriority("low"); task.setType("bug"); task.setMilestone("m-1"); task.setDueDate("2027-02-03")
		task.setPlan("p"); task.touch("2027-01-01T00:00:00Z")
		#expect(task.assignees == ["@x"] && task.labels == ["l"] && task.dependencies.isEmpty)
		#expect(task.priority == "low" && task.type == "bug" && task.milestone == "m-1" && task.dueDate == "2027-02-03")
		#expect(task.updatedDate == "2027-01-01T00:00:00Z")
		task.setPriority(nil)
		#expect(task.priority == nil)
	}

	@Test("renaming changes the file name and moving changes the path")
	func renaming() throws {
		var task = try Fixtures.task("rich.md", path: "backlog/tasks/task-1 - Old.md")
		task.setTitle("New: title, here")
		#expect(task.path == "backlog/tasks/task-1 - New-title-here.md")
		task.move(to: "backlog/archive/tasks/task-1 - New-title-here.md")
		#expect(task.isArchived)
		#expect(BacklogPaths.renamed("a.md", id: "TASK-3", title: "X") == "/task-3 - X.md")
	}

	@Test("drafts are recognised")
	func draft() throws {
		let task = try BacklogTask(path: "backlog/drafts/d.md", text: "---\nid: DRAFT-1\ntitle: D\n---\n")
		#expect(task.isDraft)
		#expect(task.idNumbers == [1])
		#expect(task.ordinal == nil)
		let odd = try BacklogTask(path: "x", text: "---\ntitle: D\n---\n")
		#expect(odd.id.isEmpty && odd.idNumbers.isEmpty && odd.status.isEmpty)
	}

	@Test("file names match what the CLI produced", arguments: [
		("TASK-1", "Rich: \"quoted\" title: with colon", "task-1 - Rich-quoted-title-with-colon.md"),
		("TASK-2", "Read and write the Backlog.md format without loss", "task-2 - Read-and-write-the-Backlog.md-format-without-loss.md"),
		("TASK-8", "Combined views for Needs Me, Blockers and Action Items", "task-8 - Combined-views-for-Needs-Me-Blockers-and-Action-Items.md"),
		("TASK-1.1", "Sub", "task-1.1 - Sub.md"),
	])
	func fileNames(id: String, title: String, expected: String) {
		#expect(BacklogPaths.fileName(id: id, title: title) == expected)
	}
}

@Suite("Tolerance")
struct ToleranceTests {
	@Test("ignores malformed lines instead of failing")
	func malformed() throws {
		let text = """
		---
		id: TASK-1
		assignee:
		  - '@a'
		  # a comment
		---

		## Acceptance Criteria
		<!-- AC:BEGIN -->
		- [ ] #x not numbered
		- [ ] #3
		- [ ] #2 fine
		not a checklist line
		<!-- AC:END -->

		## Comments

		<!-- COMMENTS:BEGIN -->
		<!-- COMMENTS:END -->
		"""
		var task = try BacklogTask(path: "backlog/tasks/t.md", text: text)
		#expect(task.assignees == ["@a"])
		#expect(task.acceptanceCriteria == [ChecklistItem(index: 2, isChecked: false, text: "fine")])
		#expect(task.comments.isEmpty)
		#expect(task.title.isEmpty && task.plan.isEmpty && task.notes.isEmpty && task.finalSummary.isEmpty)
		task.addComment(author: "@a", text: "first", at: "2026-01-01T00:00:00Z")
		#expect(task.comments.map(\.text) == ["first"])
		#expect(task.fileText.contains("<!-- COMMENTS:BEGIN -->\nauthor: @a"))
	}
}
