import Foundation
import Testing
@testable import FrontLogCore

/// Loads files written by the real Backlog.md CLI (version 1.57.4).
enum Fixtures {
	static func text(_ name: String) throws -> String {
		let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
		return try String(contentsOf: url, encoding: .utf8)
	}

	static func task(_ name: String, path: String = "backlog/tasks/x.md") throws -> BacklogTask {
		try BacklogTask(path: path, text: text(name))
	}

	static func load(_ name: String) throws -> BacklogTask { try task(name) }

	/// A task built from scratch with the given frontmatter keys.
	static func make(id: String, status: String = "To Do", ordinal: Int? = nil, path: String? = nil,
		assignee: [String] = [], labels: [String] = [], dependencies: [String] = [],
		ac: [(Bool, String)] = [], updated: String? = nil) throws -> BacklogTask {
		var lines = ["---", "id: \(id)", "title: T \(id)", "status: \(status)"]
		lines += assignee.isEmpty ? ["assignee: []"] : ["assignee:"] + assignee.map { "  - '\($0)'" }
		lines += ["created_date: '2026-01-01T00:00:00Z'"]
		if let updated { lines += ["updated_date: '\(updated)'"] }
		lines += labels.isEmpty ? ["labels: []"] : ["labels:"] + labels.map { "  - \($0)" }
		lines += dependencies.isEmpty ? ["dependencies: []"] : ["dependencies:"] + dependencies.map { "  - \($0)" }
		if let ordinal { lines += ["ordinal: \(ordinal)"] }
		lines += ["---", ""]
		if !ac.isEmpty {
			lines += ["## Acceptance Criteria", "<!-- AC:BEGIN -->"]
			lines += ac.enumerated().map { "- [\($1.0 ? "x" : " ")] #\($0 + 1) \($1.1)" }
			lines += ["<!-- AC:END -->", ""]
		}
		return try BacklogTask(path: path ?? "backlog/tasks/\(id.lowercased()) - T.md", text: lines.joined(separator: "\n"))
	}
}
