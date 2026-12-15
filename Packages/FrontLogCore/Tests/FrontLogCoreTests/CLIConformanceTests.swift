#if os(macOS)
import Foundation
import Testing
@testable import FrontLogCore

/// Edits files with FrontLogCore, then asks the real `backlog` CLI to read them.
/// Skipped when the CLI is not installed. Works in a throwaway temp repo only.
@Suite("Backlog CLI conformance", .enabled(if: CLI.isInstalled))
struct CLIConformanceTests {
	@Test("the CLI reads what FrontLogCore writes and doctor stays clean")
	func editedFilesAreReadByTheCLI() throws {
		let repo = try CLI.makeRepo()
		defer { try? FileManager.default.removeItem(at: repo) }
		_ = try CLI.run(["task", "create", "Original title", "-d", "Why", "--ac", "first", "--ac", "second"], in: repo)

		let tasksDir = repo.appendingPathComponent("backlog/tasks")
		let oldName = try #require(FileManager.default.contentsOfDirectory(atPath: tasksDir.path).first)
		var task = try BacklogTask(path: "backlog/tasks/\(oldName)", text: String(contentsOfFile: tasksDir.appendingPathComponent(oldName).path, encoding: .utf8))

		task.setTitle("Edited: a \"quoted\" title")
		task.setStatus("In Progress")
		task.setLabels(["human", "needs review"])
		task.setPriority("high")
		task.setChecked(true, item: 2, in: .acceptanceCriteria)
		task.setPlan("1. Do it")
		task.addComment(author: "@front-log", text: "From the app", at: "2026-12-15T10:00:00Z")
		task.touch("2026-12-15T10:00:00Z")

		try FileManager.default.removeItem(at: tasksDir.appendingPathComponent(oldName))
		let newName = String(task.path.split(separator: "/").last!)
		try task.fileText.write(to: tasksDir.appendingPathComponent(newName), atomically: true, encoding: .utf8)

		let view = try CLI.run(["task", "view", "TASK-1", "--plain"], in: repo)
		#expect(view.contains("Edited: a \"quoted\" title"))
		#expect(view.contains("In Progress"))
		#expect(view.contains("needs review"))
		#expect(view.contains("[x] #2 second"))
		#expect(view.contains("[ ] #1 first"))
		#expect(view.contains("From the app"))
		#expect(view.contains("1. Do it"))
		#expect(try CLI.run(["doctor"], in: repo).contains("No duplicate IDs"))
	}

	@Test("a task moved to the archive by Clean Up is archived as far as the CLI is concerned")
	func archiveMove() throws {
		let repo = try CLI.makeRepo()
		defer { try? FileManager.default.removeItem(at: repo) }
		_ = try CLI.run(["task", "create", "Finished work"], in: repo)
		_ = try CLI.run(["task", "create", "Open work"], in: repo)
		_ = try CLI.run(["task", "edit", "TASK-1", "-s", "Done"], in: repo)

		let tasksDir = repo.appendingPathComponent("backlog/tasks")
		let config = BacklogConfig(parsing: try String(contentsOf: repo.appendingPathComponent("backlog/config.yml"), encoding: .utf8))
		let location = BacklogLocation(directory: "backlog", configPath: "backlog/config.yml", config: config)
		let tasks = try FileManager.default.contentsOfDirectory(atPath: tasksDir.path).map { name in
			try BacklogTask(path: "backlog/tasks/\(name)", text: String(contentsOfFile: tasksDir.appendingPathComponent(name).path, encoding: .utf8))
		}
		let moves = CleanupPlanner.plan(tasks: tasks, location: location, now: Date())
		#expect(moves.map(\.taskID) == ["TASK-1"])
		for move in moves {
			let destination = repo.appendingPathComponent(move.to)
			try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
			try FileManager.default.moveItem(at: repo.appendingPathComponent(move.from), to: destination)
		}

		let list = try CLI.run(["task", "list", "--plain"], in: repo)
		#expect(!list.contains("Finished work"))
		#expect(list.contains("Open work"))
		#expect(try CLI.run(["task", "view", "TASK-1", "--plain"], in: repo).contains("Finished work"))
		#expect(try CLI.run(["doctor"], in: repo).contains("No duplicate IDs"))
	}
}

/// Runs the `backlog` CLI.
enum CLI {
	static var isInstalled: Bool { (try? run(["--version"], in: FileManager.default.temporaryDirectory)) != nil }

	static func makeRepo() throws -> URL {
		let repo = FileManager.default.temporaryDirectory.appendingPathComponent("front-log-test-\(UUID().uuidString)")
		try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
		_ = try shell("/usr/bin/git", ["init", "-q"], in: repo)
		_ = try run(["init", "Test", "--defaults", "--integration-mode", "none"], in: repo)
		return repo
	}

	@discardableResult
	static func run(_ arguments: [String], in directory: URL) throws -> String {
		try shell("/usr/bin/env", ["backlog"] + arguments, in: directory)
	}

	private static func shell(_ tool: String, _ arguments: [String], in directory: URL) throws -> String {
		let process = Process()
		process.executableURL = URL(fileURLWithPath: tool)
		process.arguments = arguments
		process.currentDirectoryURL = directory
		var environment = ProcessInfo.processInfo.environment
		environment["PATH"] = (environment["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin"
		process.environment = environment
		let pipe = Pipe()
		process.standardOutput = pipe
		process.standardError = pipe
		try process.run()
		let data = pipe.fileHandleForReading.readDataToEndOfFile()
		process.waitUntilExit()
		guard process.terminationStatus == 0 else { throw CocoaError(.executableNotLoadable) }
		return String(decoding: data, as: UTF8.self)
	}
}
#endif
