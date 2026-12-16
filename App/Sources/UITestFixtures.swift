import FrontLogCore
import Foundation

/// A small repo for UI tests: a few tasks across statuses, a dependency, a human-needed label and checklists.
enum UITestFixtures {
	static let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "tester")
	static let repository = Repository(id: "1", fullName: "tester/demo", defaultBranch: "main", isPrivate: false)

	static func makeHost() -> InMemoryGitHost {
		let host = InMemoryGitHost()
		host.add(repository, files: files)
		host.addBranch("feature", to: repository, files: files.merging([
			"backlog/tasks/task-4 - Only on the feature branch.md": task(4, "Only on the feature branch", status: "To Do"),
		]) { $1 })
		host.add(
			Repository(id: "2", fullName: "tester/empty", defaultBranch: "main", isPrivate: true),
			files: ["README.md": "No backlog here"]
		)
		return host
	}

	private static func task(_ n: Int, _ title: String, status: String, extra: String = "", body: String = "") -> String {
		"""
		---
		id: TASK-\(n)
		title: \(title)
		status: \(status)
		created_date: '2026-12-01T10:00:00Z'
		\(extra)---

		## Description

		<!-- SECTION:DESCRIPTION:BEGIN -->
		Description of \(title).
		<!-- SECTION:DESCRIPTION:END -->
		\(body)
		"""
	}

	static let files: [String: String] = [
		"backlog/config.yml": "project_name: \"Demo\"\nstatuses: [\"To Do\", \"In Progress\", \"Done\"]\ndefault_status: \"To Do\"\n",
		"backlog/tasks/task-1 - Write the docs.md": task(1, "Write the docs", status: "To Do", extra: "labels:\n  - human\npriority: high\n", body: "\n## Acceptance Criteria\n<!-- AC:BEGIN -->\n- [ ] #1 Docs are readable\n- [ ] #2 Docs are accurate\n<!-- AC:END -->\n"),
		"backlog/tasks/task-2 - Build the thing.md": task(2, "Build the thing", status: "In Progress", extra: "dependencies:\n  - TASK-1\n"),
		"backlog/tasks/task-3 - Ship it.md": task(3, "Ship it", status: "Done"),
		"backlog/drafts/draft-1 - Maybe later.md": "---\nid: DRAFT-1\ntitle: Maybe later\nstatus: Draft\ncreated_date: '2026-12-01T10:00:00Z'\n---\n\n## Description\n\n<!-- SECTION:DESCRIPTION:BEGIN -->\nAn idea.\n<!-- SECTION:DESCRIPTION:END -->\n",
	]
}
