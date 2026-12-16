import Foundation
import Testing
@testable import FrontLogCore

private let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "dflax")
private let repo = Repository(id: "1", fullName: "dflax/frontlog", defaultBranch: "master", isPrivate: false)
private let ref = RepoRef(account: account, repository: repo)
private let clock = Date(timeIntervalSince1970: 1_800_000_000)
private let config = "project_name: \"P\"\nstatuses: [\"To Do\", \"In Progress\", \"Done\"]\ndefault_status: \"To Do\"\n"
private let base: [String: String] = [
	"backlog/config.yml": config,
	"backlog/tasks/task-3 - Gamma.md": "---\nid: TASK-3\ntitle: Gamma\nstatus: To Do\n---\n",
	"backlog/archive/tasks/task-9 - Old.md": "---\nid: TASK-9\ntitle: Old\nstatus: Done\n---\n",
	"backlog/drafts/draft-2 - Idea.md": "---\nid: DRAFT-2\ntitle: Idea\nstatus: Draft\nlabels: []\n---\n\n## Description\n\n<!-- SECTION:DESCRIPTION:BEGIN -->\nMaybe\n<!-- SECTION:DESCRIPTION:END -->\n",
]

/// Delegates to a real in-memory host but always reports a conflict, or another failure, on commit.
private struct RefusingHost: GitHostClient {
	var inner: InMemoryGitHost
	var error: HostError
	func repositories() async throws -> [Repository] { try await inner.repositories() }
	func branches(in repository: Repository) async throws -> [Branch] { try await inner.branches(in: repository) }
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { try await inner.files(in: repository, at: commit) }
	func readFile(in repository: Repository, blob: String) async throws -> String { try await inner.readFile(in: repository, blob: blob) }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String { throw error }
}

@MainActor private func opened(_ host: InMemoryGitHost, as client: (any GitHostClient)? = nil) async throws -> Workspace {
	let store = InMemoryCredentialStore()
	try store.save(StoredAccount(account: account, credential: Credential(accessToken: "t")))
	let manager = AccountManager(store: store, transport: StubTransport())
	try manager.load()
	let used: any GitHostClient = client ?? host
	let workspace = Workspace(accounts: manager, preferences: InMemoryPreferences(), now: { clock }, clientOverride: { _ in used })
	await workspace.open(ref)
	return workspace
}

@Suite struct BacklogIDTests {
	@Test func highestNumberIgnoresOtherPrefixesSubtasksAndNonMarkdown() {
		let paths = [
			"backlog/tasks/task-3 - A.md", "backlog/archive/tasks/task-12 - B.md", "backlog/tasks/task-4.7 - Sub.md",
			"backlog/drafts/draft-30 - D.md", "backlog/tasks/task-99 - Notes.txt", "backlog/tasks/other-50 - X.md", "backlog/tasks/task-x - Y.md",
		]
		#expect(BacklogIDs.highest(prefix: "task", in: paths) == 12)
		#expect(BacklogIDs.highest(prefix: "TASK", in: paths) == 12)
		#expect(BacklogIDs.highest(prefix: "draft", in: paths) == 30)
		#expect(BacklogIDs.highest(prefix: "task", in: []) == 0)
	}
}

@Suite struct NewTaskFileTests {
	private let location = BacklogLocation(directory: "backlog", configPath: "backlog/config.yml", config: BacklogConfig(parsing: config))

	@Test func aTaskGetsTheDefaultStatusAndEveryField() throws {
		let input = NewTaskInput(title: "Fix: the thing", description: "Why", priority: "high", labels: ["human"], assignees: ["@me"], acceptanceCriteria: ["works", "  ", "tested"])
		let task = try BacklogTask.make(input, number: 7, isDraft: false, location: location, createdAt: "2026-12-16T10:00:00Z", ordinal: 2000)
		#expect(task.id == "TASK-7" && task.status == "To Do" && !task.isDraft)
		#expect(task.path == "backlog/tasks/task-7 - Fix-the-thing.md")
		#expect(task.priority == "high" && task.labels == ["human"] && task.assignees == ["@me"] && task.ordinal == 2000)
		#expect(task.createdDate == "2026-12-16T10:00:00Z" && task.title == "Fix: the thing")
		#expect(task.description == "Why" && task.acceptanceCriteria.map(\.text) == ["works", "tested"])
	}

	@Test func aDraftHasDraftStatusNoOrdinalAndNoOptionalSections() throws {
		let task = try BacklogTask.make(NewTaskInput(title: "  Idea  "), number: 1, isDraft: true, location: location, createdAt: "2026-12-16T10:00:00Z", ordinal: 5000)
		#expect(task.id == "DRAFT-1" && task.status == "Draft" && task.isDraft && task.ordinal == nil)
		#expect(task.path == "backlog/drafts/draft-1 - Idea.md" && task.title == "Idea")
		#expect(task.description.isEmpty && task.acceptanceCriteria.isEmpty && task.priority == nil)
	}

	@Test func promotingMovesTheDraftAndKeepsItsContent() throws {
		var task = try BacklogTask(path: "backlog/drafts/draft-2 - Idea.md", text: base["backlog/drafts/draft-2 - Idea.md"]!)
		task.promote(number: 10, location: location)
		#expect(task.id == "TASK-10" && task.status == "To Do" && task.path == "backlog/tasks/task-10 - Idea.md")
		#expect(task.description == "Maybe")
	}
}

@MainActor @Suite struct CreationTests {
	private func host(_ files: [String: String] = base) -> InMemoryGitHost {
		let host = InMemoryGitHost()
		host.add(repo, files: files)
		return host
	}

	@Test func theNextTaskNumberSkipsArchivedAndOtherBranchTasks() async throws {
		let host = host()
		host.addBranch("feature", to: repo, files: base.merging(["backlog/tasks/task-14 - Elsewhere.md": "---\nid: TASK-14\n---\n"]) { $1 })
		let workspace = try await opened(host)
		let id = try await workspace.create(NewTaskInput(title: "New work", priority: "low"))
		#expect(id == "TASK-15")
		let written = try #require(host.files(of: repo, branch: "master")["backlog/tasks/task-15 - New-work.md"])
		#expect(written.contains("priority: low") && written.contains("ordinal: 1000"))
		#expect(workspace.task(id: "TASK-15")?.title == "New work")
		#expect(workspace.loadedProject?.branch.head == "master-2")
		#expect(workspace.lastSync == clock)
	}

	@Test func draftsHaveTheirOwnNumbers() async throws {
		let host = host()
		let workspace = try await opened(host)
		let id = try await workspace.create(NewTaskInput(title: "Maybe later"), asDraft: true)
		#expect(id == "DRAFT-3")
		#expect(host.files(of: repo, branch: "master")["backlog/drafts/draft-3 - Maybe-later.md"] != nil)
		#expect(workspace.loadedProject?.drafts.map(\.id).sorted() == ["DRAFT-2", "DRAFT-3"])
		#expect(workspace.loadedProject?.tasks.count == 1)
	}

	@Test func promotingADraftCreatesATaskAndRemovesTheDraft() async throws {
		let host = host()
		let workspace = try await opened(host)
		let id = try await workspace.promote(draft: "DRAFT-2")
		#expect(id == "TASK-10")
		let files = host.files(of: repo, branch: "master")
		#expect(files["backlog/drafts/draft-2 - Idea.md"] == nil)
		#expect(files["backlog/tasks/task-10 - Idea.md"]?.contains("id: TASK-10") == true)
		#expect(workspace.loadedProject?.drafts.isEmpty == true)
		await #expect(throws: HostError.notFound) { try await workspace.promote(draft: "DRAFT-2") }
	}

	@Test func aDraftCanBeEditedLikeATask() async throws {
		let host = host()
		let workspace = try await opened(host)
		#expect(await workspace.edit(["DRAFT-2"], summary: "Rename") { $0.setTitle("Better idea") })
		#expect(host.files(of: repo, branch: "master")["backlog/drafts/draft-2 - Better-idea.md"] != nil)
		#expect(workspace.loadedProject?.drafts.map(\.title) == ["Better idea"])
	}

	@Test func aMovedBranchIsReloadedAndTheIDChosenAgain() async throws {
		let host = host()
		let workspace = try await opened(host)
		// Another writer lands TASK-10 between our load and our commit.
		host.simulateOutsideCommit(to: repo, branch: "master", path: "backlog/tasks/task-10 - Racer.md", text: "---\nid: TASK-10\ntitle: Racer\nstatus: To Do\n---\n")
		let id = try await workspace.create(NewTaskInput(title: "Mine"))
		#expect(id == "TASK-11")
		let files = host.files(of: repo, branch: "master")
		#expect(files["backlog/tasks/task-10 - Racer.md"] != nil && files["backlog/tasks/task-11 - Mine.md"] != nil)
	}

	@Test func persistentConflictsAndOtherFailuresAreThrown() async throws {
		let host = host()
		let conflicting = try await opened(host, as: RefusingHost(inner: host, error: .conflict))
		await #expect(throws: HostError.conflict) { try await conflicting.create(NewTaskInput(title: "x")) }
		let down = try await opened(host, as: RefusingHost(inner: host, error: .unauthorized))
		await #expect(throws: HostError.unauthorized) { try await down.create(NewTaskInput(title: "x")) }
		#expect(host.files(of: repo, branch: "master").keys.contains { $0.contains("x.md") } == false)
	}

	@Test func creatingWithoutAnOpenProjectFails() async throws {
		let workspace = try await opened(host())
		workspace.close()
		await #expect(throws: HostError.notFound) { try await workspace.create(NewTaskInput(title: "x")) }
	}
}

#if os(macOS)
@Suite("Created tasks and the CLI", .enabled(if: CLI.isInstalled))
struct CreationConformanceTests {
	@Test("the CLI reads a task and a draft created by FrontLogCore, and an app-promoted draft")
	func cliReadsCreatedFiles() throws {
		let repo = try CLI.makeRepo()
		defer { try? FileManager.default.removeItem(at: repo) }
		_ = try CLI.run(["task", "create", "Existing"], in: repo)
		let config = BacklogConfig(parsing: try String(contentsOf: repo.appendingPathComponent("backlog/config.yml"), encoding: .utf8))
		let location = BacklogLocation(directory: "backlog", configPath: "backlog/config.yml", config: config)

		func write(_ task: BacklogTask) throws {
			let url = repo.appendingPathComponent(task.path)
			try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
			try task.fileText.write(to: url, atomically: true, encoding: .utf8)
		}
		let input = NewTaskInput(title: "From the phone", description: "Capture", priority: "high", labels: ["human"], acceptanceCriteria: ["a", "b"])
		try write(BacklogTask.make(input, number: 2, isDraft: false, location: location, createdAt: "2026-12-16T10:00:00Z", ordinal: 2000))
		var draft = try BacklogTask.make(NewTaskInput(title: "Maybe"), number: 1, isDraft: true, location: location, createdAt: "2026-12-16T10:00:00Z", ordinal: nil)
		try write(draft)

		let view = try CLI.run(["task", "view", "TASK-2", "--plain"], in: repo)
		#expect(view.contains("From the phone") && view.contains("[ ] #2 b") && view.contains("Priority: High") && view.contains("Labels: human"))
		#expect(try CLI.run(["draft", "view", "1", "--plain"], in: repo).contains("Maybe"))

		try FileManager.default.removeItem(at: repo.appendingPathComponent(draft.path))
		draft.promote(number: 3, location: location)
		try write(draft)
		#expect(try CLI.run(["task", "view", "TASK-3", "--plain"], in: repo).contains("Maybe"))
		#expect(try CLI.run(["doctor"], in: repo).contains("No duplicate IDs"))
	}
}
#endif
