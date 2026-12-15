import Foundation
import Testing
@testable import FrontLogCore

@Suite("Configuration and location")
struct ConfigTests {
	@Test("reads a CLI config")
	func config() throws {
		let config = BacklogConfig(parsing: try Fixtures.text("config.yml"))
		#expect(config.projectName == "Demo")
		#expect(config.statuses == ["To Do", "In Progress", "Done"])
		#expect(config.defaultStatus == "To Do")
		#expect(config.taskPrefix == "task")
		#expect(config.finalStatus == "Done")
		#expect(config.backlogDirectory == nil)
	}

	@Test("falls back to default statuses and prefix")
	func defaults() {
		let config = BacklogConfig(parsing: "project_name: x\n")
		#expect(config.statuses == ["To Do", "In Progress", "Done"])
		#expect(config.taskPrefix == "task")
		let custom = BacklogConfig(parsing: "statuses: [Idea, Doing, Shipped]\nbacklog_directory: \"tools/b\"\n")
		#expect(custom.finalStatus == "Shipped" && custom.defaultStatus == "Idea" && custom.backlogDirectory == "tools/b")
	}

	@Test("finds the project in each supported place", arguments: [
		("backlog/config.yml", "backlog"), (".backlog/config.yml", ".backlog"),
		("backlog.config.yml", "tools/b"),
	])
	func locate(config: String, directory: String) throws {
		let read: (String) throws -> String = { _ in "project_name: P\nbacklog_directory: \"tools/b\"\n" }
		let found = try BacklogLocation.locate(paths: [config, "README.md"], readFile: read)
		let location = try #require(found)
		#expect(location.configPath == config)
		#expect(location.directory == directory)
		#expect(location.tasksDirectory == directory + "/tasks")
		#expect(location.archivedTasksDirectory == directory + "/archive/tasks")
		#expect(location.draftsDirectory == directory + "/drafts")
	}

	@Test("root config without a directory means backlog, and no config means no project")
	func rootDefault() throws {
		let found = BacklogLocation.locate(paths: ["backlog.config.yml"]) { _ in "project_name: P\n" }
		let location = try #require(found)
		#expect(location.directory == "backlog")
		#expect(BacklogLocation.locate(paths: ["README.md"]) { _ in "" } == nil)
	}

	@Test("propagates read errors")
	func readError() {
		struct Failure: Error {}
		#expect(throws: Failure.self) { try BacklogLocation.locate(paths: ["backlog/config.yml"]) { _ in throw Failure() } }
	}
}

@Suite("Combined views")
struct QueryTests {
	let config = BacklogConfig(parsing: "statuses: [\"To Do\", \"In Progress\", \"Done\"]\n")

	@Test("the board follows configured statuses and CLI ordering")
	func board() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-10", ordinal: 1000), Fixtures.make(id: "TASK-2", ordinal: 1000),
			Fixtures.make(id: "TASK-3", ordinal: 500), Fixtures.make(id: "TASK-4"),
			Fixtures.make(id: "TASK-5", status: "In Progress"), Fixtures.make(id: "TASK-6", status: "Weird"),
			Fixtures.make(id: "TASK-1.1"), Fixtures.make(id: "TASK-7", status: "Done", path: "backlog/archive/tasks/x.md"),
			BacklogTask(path: "backlog/drafts/d.md", text: "---\nid: DRAFT-1\nstatus: Draft\n---\n"),
		]
		let board = TaskQueries(config: config, tasks: tasks).board()
		#expect(board.map(\.status) == ["To Do", "In Progress", "Done", "Weird"])
		#expect(board[0].tasks.map(\.id) == ["TASK-3", "TASK-2", "TASK-10", "TASK-1.1", "TASK-4"])
		#expect(board[1].tasks.map(\.id) == ["TASK-5"])
		#expect(board[2].tasks.isEmpty)
		#expect(board[3].tasks.map(\.id) == ["TASK-6"])
	}

	@Test("a task is blocked by dependencies that are not done or cannot be found")
	func blocked() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-1", status: "Done"), Fixtures.make(id: "TASK-2"),
			Fixtures.make(id: "TASK-3", dependencies: ["TASK-1"]),
			Fixtures.make(id: "TASK-4", dependencies: ["task-2", "TASK-1", "TASK-99"]),
			Fixtures.make(id: "TASK-5", status: "Done", dependencies: ["TASK-2"]),
			Fixtures.make(id: "TASK-6", status: "Done", path: "backlog/archive/tasks/t6.md"),
			Fixtures.make(id: "TASK-7", dependencies: ["TASK-6"]),
		]
		let blocked = TaskQueries(config: config, tasks: tasks).blocked()
		#expect(blocked.map(\.task.id) == ["TASK-4"])
		#expect(blocked[0].blockers.map(\.dependencyID) == ["task-2", "TASK-99"])
		#expect(blocked[0].blockers[0].task?.id == "TASK-2")
		#expect(blocked[0].blockers[1].task == nil)
	}

	@Test("needs-human matches the assignee or a marker label, ignoring case and @")
	func needsHuman() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-1", assignee: ["@Dan"]), Fixtures.make(id: "TASK-2", labels: ["Human"]),
			Fixtures.make(id: "TASK-3", labels: ["by me"]), Fixtures.make(id: "TASK-4"),
			Fixtures.make(id: "TASK-5", status: "Done", labels: ["human"]),
			Fixtures.make(id: "TASK-6", assignee: ["@other"]),
		]
		let queries = TaskQueries(config: config, tasks: tasks)
		#expect(queries.needsHuman(user: "dan").map(\.id) == ["TASK-1", "TASK-2"])
		#expect(queries.needsHuman(user: "@dan", markers: ["By Me"]).map(\.id) == ["TASK-1", "TASK-3"])
		#expect(queries.needsHuman(user: nil, markers: []).isEmpty)
		#expect(queries.needsHuman(user: "  ").map(\.id) == ["TASK-2"])
	}

	@Test("action items are the unchecked checklist entries of unfinished tasks")
	func actionItems() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-1", ac: [(true, "done"), (false, "open one")]),
			Fixtures.make(id: "TASK-2", status: "Done", ac: [(false, "ignored")]),
			Fixtures.make(id: "TASK-3"),
			Fixtures.load("rich.md"),
		]
		let items = TaskQueries(config: config, tasks: tasks).actionItems()
		#expect(items.map(\.item.text) == ["first", "d1", "open one"])
		#expect(items.map(\.section) == [.acceptanceCriteria, .definitionOfDone, .acceptanceCriteria])
		#expect(items[0].task.id == "TASK-1")
		#expect(items[2].task.id == "TASK-1")
		#expect(items[2].item.index == 2)
	}
}

@Suite("Clean Up")
struct CleanupTests {
	let location = BacklogLocation(directory: "backlog", configPath: "backlog/config.yml", config: BacklogConfig(parsing: ""))
	let now = ISO8601DateFormatter().date(from: "2026-12-15T00:00:00Z")!

	@Test("archives every finished active task by default and keeps the file name")
	func all() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-1", status: "Done", path: "backlog/tasks/task-1 - A.md"),
			Fixtures.make(id: "TASK-2", status: "In Progress"),
			Fixtures.make(id: "TASK-3", status: "Done", path: "backlog/archive/tasks/task-3 - C.md"),
			BacklogTask(path: "backlog/drafts/d.md", text: "---\nid: DRAFT-1\nstatus: Done\n---\n"),
		]
		let plan = CleanupPlanner.plan(tasks: tasks, location: location, now: now)
		#expect(plan == [ArchiveMove(taskID: "TASK-1", from: "backlog/tasks/task-1 - A.md", to: "backlog/archive/tasks/task-1 - A.md")])
	}

	@Test("the age filter counts from the last update, then creation, and rejects unreadable dates")
	func age() throws {
		let tasks = try [
			Fixtures.make(id: "TASK-1", status: "Done", updated: "2026-12-01T00:00:00Z"),
			Fixtures.make(id: "TASK-2", status: "Done", updated: "2026-12-14T00:00:00Z"),
			Fixtures.make(id: "TASK-3", status: "Done"),
			Fixtures.make(id: "TASK-4", status: "Done", updated: "2026-12-10"),
			Fixtures.make(id: "TASK-5", status: "Done", updated: "garbage"),
		]
		let week = CleanupPlanner.plan(tasks: tasks, location: location, minimumAgeDays: 7, now: now)
		#expect(week.map(\.taskID) == ["TASK-1", "TASK-3"])
		let four = CleanupPlanner.plan(tasks: tasks, location: location, minimumAgeDays: 4, now: now)
		#expect(four.map(\.taskID) == ["TASK-1", "TASK-3", "TASK-4"])
	}

	@Test("archive path of a bare file name")
	func bare() {
		#expect(CleanupPlanner.archivePath("x.md", location: location) == "backlog/archive/tasks/x.md")
		#expect(CleanupPlanner.archivePath("", location: location) == "backlog/archive/tasks/")
	}
}

@Suite struct ChecklistEditingTests {
	@Test func rewordedLinesResetAndMatchingLinesKeepTheirState() throws {
		var task = try BacklogTask(path: "backlog/tasks/task-1 - A.md", text: "---\nid: TASK-1\ntitle: A\nstatus: To Do\n---\n\n## Acceptance Criteria\n<!-- AC:BEGIN -->\n- [x] #1 Done one\n- [ ] #2 Open one\n- [x] #3 Done one\n<!-- AC:END -->\n")
		task.replaceChecklist(.acceptanceCriteria, withLines: ["Open one", "  ", "Done one", "Brand new", "Done one"])
		#expect(task.acceptanceCriteria.map(\.text) == ["Open one", "Done one", "Brand new", "Done one"])
		#expect(task.acceptanceCriteria.map(\.isChecked) == [false, true, false, true])
		#expect(task.acceptanceCriteria.map(\.index) == [1, 2, 3, 4])
		task.replaceChecklist(.acceptanceCriteria, withLines: [])
		#expect(task.acceptanceCriteria.isEmpty)
	}
}
