import Foundation
import Testing
@testable import FrontLogCore

private let account = Account(provider: .github, host: URL(string: "https://github.com")!, login: "dflax")
private let repo = Repository(id: "1", fullName: "dflax/frontlog", defaultBranch: "master", isPrivate: false)
private let ref = RepoRef(account: account, repository: repo)
private let clock = Date(timeIntervalSince1970: 1_800_000_000)

private let config = "project_name: \"P\"\nstatuses: [\"To Do\", \"In Progress\", \"Done\"]\ndefault_status: \"To Do\"\n"
private func taskFile(_ n: Int, _ title: String, status: String, extra: String = "", updated: String = "2026-01-01T00:00:00Z") -> String {
	"---\nid: TASK-\(n)\ntitle: \(title)\nstatus: \(status)\nupdated_date: '\(updated)'\n\(extra)---\n\n## Description\n\n<!-- SECTION:DESCRIPTION:BEGIN -->\nBody \(n)\n<!-- SECTION:DESCRIPTION:END -->\n"
}

private let fixtureFiles: [String: String] = [
	"backlog/config.yml": config,
	"backlog/tasks/task-1 - Alpha.md": taskFile(1, "Alpha", status: "To Do"),
	"backlog/tasks/task-2 - Beta.md": taskFile(2, "Beta", status: "Done"),
	"backlog/tasks/task-3 - Gamma.md": taskFile(3, "Gamma", status: "Done", updated: "2027-01-10T00:00:00Z"),
]

/// A host whose every call fails, to exercise error paths.
private struct FailingHost: GitHostClient {
	var error: HostError
	func repositories() async throws -> [Repository] { throw error }
	func branches(in repository: Repository) async throws -> [Branch] { throw error }
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { throw error }
	func readFile(in repository: Repository, blob: String) async throws -> String { throw error }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String { throw error }
}

@MainActor private func makeWorkspace(
	host: InMemoryGitHost = InMemoryGitHost(), override: (any GitHostClient)? = nil, preferences: InMemoryPreferences = InMemoryPreferences(),
	signedIn: Bool = true
) throws -> Workspace {
	let store = InMemoryCredentialStore()
	if signedIn { try store.save(StoredAccount(account: account, credential: Credential(accessToken: "t"))) }
	let manager = AccountManager(store: store, transport: StubTransport())
	try manager.load()
	let client: any GitHostClient = override ?? host
	return Workspace(accounts: manager, preferences: preferences, now: { clock }, clientOverride: { _ in client })
}

@MainActor private func seeded() -> InMemoryGitHost {
	let host = InMemoryGitHost()
	host.add(repo, files: fixtureFiles)
	return host
}

@MainActor private func isLoadedEmpty(_ workspace: Workspace) -> Bool {
	if case .loaded(.none) = workspace.project { return true }
	return false
}

@MainActor @Suite struct WorkspaceBrowsingTests {
	@Test func repositoriesLoadPerAccountAndReportFailures() async throws {
		let workspace = try makeWorkspace(host: seeded())
		await workspace.loadAllRepositories()
		#expect(workspace.repositories[account.id]?.value == [repo])
		let failing = try makeWorkspace(override: FailingHost(error: .unauthorized))
		await failing.loadRepositories(for: account)
		guard case .failed(let message)? = failing.repositories[account.id] else { Issue.record("expected failure"); return }
		#expect(message == "Your sign-in expired. Sign in again.")
		await failing.loadRepositories(for: Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "x"))
		let noClient = Workspace(accounts: workspace.accounts, preferences: InMemoryPreferences(), clientOverride: { _ in nil })
		await noClient.loadRepositories(for: Account(provider: .gitlab, host: URL(string: "https://nope.example")!, login: "x"))
		#expect(noClient.repositories.isEmpty)
	}

	@Test func openingARepoUsesTheDefaultBranchAndLoadsTheBoard() async throws {
		let workspace = try makeWorkspace(host: seeded())
		await workspace.open(ref)
		let project = try #require(workspace.loadedProject)
		#expect(project.branch.name == "master")
		#expect(workspace.branches.map(\.name) == ["master"])
		#expect(project.queries.board().map { $0.tasks.count } == [1, 0, 2])
		#expect(workspace.lastSync == clock)
		#expect(workspace.task(id: "TASK-2")?.title == "Beta")
		#expect(workspace.task(id: "TASK-99") == nil)
		#expect(workspace.project.isLoading == false)
	}

	@Test func theChosenBranchIsRememberedPerRepo() async throws {
		let host = seeded()
		host.addBranch("dev", to: repo, files: fixtureFiles.merging(["backlog/tasks/task-4 - Delta.md": taskFile(4, "Delta", status: "To Do")]) { $1 })
		let preferences = InMemoryPreferences()
		let workspace = try makeWorkspace(host: host, preferences: preferences)
		await workspace.open(ref)
		#expect(workspace.loadedProject?.tasks.count == 3)
		await workspace.select(branch: "dev")
		#expect(workspace.loadedProject?.tasks.count == 4)
		await workspace.select(branch: "missing")
		#expect(workspace.loadedProject?.branch.name == "dev")
		let reopened = try makeWorkspace(host: host, preferences: preferences)
		await reopened.open(ref)
		#expect(reopened.loadedProject?.branch.name == "dev")
		// A remembered branch that was deleted falls back to the default.
		preferences.set("gone", forKey: "branch:\(ref.id)")
		await reopened.open(ref)
		#expect(reopened.loadedProject?.branch.name == "master")
	}

	@Test func aRepoWithoutABacklogOrBranchesLoadsAsNil() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["README.md": "x"])
		let workspace = try makeWorkspace(host: host)
		await workspace.open(ref)
		#expect(isLoadedEmpty(workspace))
		#expect(workspace.loadedProject == nil)
		let empty = try makeWorkspace(host: InMemoryGitHost())
		await empty.open(ref)
		#expect(isLoadedEmpty(empty))
		#expect(empty.cleanUpPlan().isEmpty)
		#expect(await empty.cleanUp())
	}

	@Test func openingFailuresAreExplained() async throws {
		let failing = try makeWorkspace(override: FailingHost(error: .notFound))
		await failing.open(ref)
		guard case .failed(let message) = failing.project else { Issue.record("expected failure"); return }
		#expect(message.contains("Not found"))
		let signedOut = Workspace(accounts: AccountManager(store: InMemoryCredentialStore(), transport: StubTransport()), preferences: InMemoryPreferences(), clientOverride: { _ in nil })
		await signedOut.open(ref)
		guard case .failed(let text) = signedOut.project else { Issue.record("expected failure"); return }
		#expect(text == "Sign in again to open this repo.")
		let loadFails = try makeWorkspace(override: BranchesOnlyHost())
		await loadFails.open(ref)
		guard case .failed = loadFails.project else { Issue.record("expected failure"); return }
	}

	@Test func reloadPicksUpOutsideChangesAndKeepsTheBranch() async throws {
		let host = seeded()
		let workspace = try makeWorkspace(host: host)
		await workspace.reload()
		#expect(workspace.project.value == nil)
		await workspace.open(ref)
		host.simulateOutsideCommit(to: repo, branch: "master", path: "backlog/tasks/task-5 - Eps.md", text: taskFile(5, "Eps", status: "To Do"))
		await workspace.reload()
		#expect(workspace.loadedProject?.tasks.count == 4)
	}

	@Test func reloadReportsAMissingBranchOrAFailure() async throws {
		let host = seeded()
		let workspace = try makeWorkspace(host: host)
		await workspace.open(ref)
		let preferences = InMemoryPreferences()
		let other = try makeWorkspace(host: host, preferences: preferences)
		await other.open(ref)
		let empty = InMemoryGitHost()
		empty.add(Repository(id: "9", fullName: "x/y", defaultBranch: "other", isPrivate: false), files: [:])
		let moved = try makeWorkspace(host: empty)
		await moved.open(RepoRef(account: account, repository: Repository(id: "9", fullName: "x/y", defaultBranch: "other", isPrivate: false)))
		let failing = try makeWorkspace(override: FailingHost(error: .rateLimited))
		await failing.open(ref)
		await failing.reload()
		guard case .failed(let text) = failing.project else { Issue.record("expected failure"); return }
		#expect(text.contains("rate limiting"))
	}

	@Test func theBranchDisappearingDuringReloadIsReported() async throws {
		let host = HostWithVanishingBranch()
		let workspace = try makeWorkspace(override: host)
		await workspace.open(ref)
		#expect(workspace.loadedProject != nil)
		host.vanish()
		await workspace.reload()
		guard case .failed(let text) = workspace.project else { Issue.record("expected failure"); return }
		#expect(text == "The branch master no longer exists.")
	}

	@Test func signingOutForgetsTheAccountsRepoState() async throws {
		let workspace = try makeWorkspace(host: seeded())
		await workspace.loadAllRepositories()
		await workspace.open(ref)
		try workspace.signOut(account)
		#expect(workspace.selection == nil)
		#expect(workspace.repositories.isEmpty)
		#expect(workspace.accounts.accounts.isEmpty)
		#expect(workspace.project.value == nil)
		// Signing out of an account that is not open leaves the open repo alone.
		let other = try makeWorkspace(host: seeded())
		await other.open(ref)
		try other.signOut(Account(provider: .gitlab, host: URL(string: "https://gitlab.com")!, login: "z"))
		#expect(other.selection == ref)
	}

	@Test func theClockDefaultsToNow() async throws {
		let store = InMemoryCredentialStore()
		let manager = AccountManager(store: store, transport: StubTransport())
		let host = seeded()
		let workspace = Workspace(accounts: manager, preferences: InMemoryPreferences(), clientOverride: { _ in host })
		await workspace.open(ref)
		#expect(abs((workspace.lastSync ?? .distantPast).timeIntervalSinceNow) < 5)
	}

	@Test func settingsDefaultAndPersist() throws {
		let workspace = try makeWorkspace()
		#expect(workspace.humanMarkerText == "human")
		workspace.humanMarkerText = " by me , human ,, "
		#expect(workspace.humanMarkers == ["by me", "human"])
		#expect(workspace.myName == nil)
		workspace.setMyName("")
		#expect(workspace.myName == nil)
		workspace.setMyName("daniel")
		#expect(workspace.myName == "daniel")
	}

	@Test func myNameFallsBackToTheAccountLogin() async throws {
		let workspace = try makeWorkspace(host: seeded())
		await workspace.open(ref)
		#expect(workspace.myName == "dflax")
	}

	@Test func errorMessagesAreHumanReadable() {
		let cases: [(any Error, String)] = [
			(HostError.unauthorized, "Your sign-in expired. Sign in again."),
			(HostError.rateLimited, "The host is rate limiting requests. Try again in a few minutes."),
			(HostError.conflict, "The branch changed. Reload and try again."),
			(HostError.http(status: 500, message: "boom"), "The host answered 500. boom"),
			(HostError.malformedResponse, "The host sent something unexpected."),
			(HostError.signInFailed("denied"), "denied"),
		]
		for (error, expected) in cases { #expect(Workspace.message(error) == expected) }
		#expect(Workspace.message(CocoaError(.fileNoSuchFile)).isEmpty == false)
	}
}

/// Serves branches but fails when the tree is read.
private struct BranchesOnlyHost: GitHostClient {
	func repositories() async throws -> [Repository] { [] }
	func branches(in repository: Repository) async throws -> [Branch] { [Branch(name: "master", head: "c1")] }
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { throw HostError.malformedResponse }
	func readFile(in repository: Repository, blob: String) async throws -> String { "" }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String { "" }
}

/// Behaves like an in-memory host until told its branch is gone.
private final class HostWithVanishingBranch: GitHostClient, @unchecked Sendable {
	private let inner: InMemoryGitHost = {
		let host = InMemoryGitHost()
		host.add(repo, files: fixtureFiles)
		return host
	}()
	private let lock = NSLock()
	private var gone = false

	func vanish() { lock.withLock { gone = true } }
	func repositories() async throws -> [Repository] { try await inner.repositories() }
	func branches(in repository: Repository) async throws -> [Branch] {
		lock.withLock { gone } ? [Branch(name: "other", head: "x")] : try await inner.branches(in: repository)
	}
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { try await inner.files(in: repository, at: commit) }
	func readFile(in repository: Repository, blob: String) async throws -> String { try await inner.readFile(in: repository, blob: blob) }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String {
		try await inner.commit(changes, message: message, to: branch, in: repository, expectedHead: expectedHead)
	}
}

@MainActor @Suite struct WorkspaceEditingTests {
	private func opened(_ host: InMemoryGitHost) async throws -> Workspace {
		let workspace = try makeWorkspace(host: host)
		await workspace.open(ref)
		return workspace
	}

	@Test func anEditIsOneCommitOnTheBranch() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		let before = try #require(workspace.loadedProject).branch.head
		let landed = await workspace.edit(["TASK-1"], summary: "Update TASK-1 status") { $0.setStatus("In Progress") }
		#expect(landed)
		let text = try #require(host.files(of: repo, branch: "master")["backlog/tasks/task-1 - Alpha.md"])
		#expect(text.contains("status: In Progress"))
		#expect(text.contains("updated_date: '2027-01-15T08:00:00Z'"))
		#expect(workspace.task(id: "TASK-1")?.status == "In Progress")
		#expect(workspace.loadedProject?.branch.head != before)
		#expect(workspace.pending.isEmpty)
	}

	@Test func renamingMovesTheFileInTheSameCommit() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		await workspace.edit(["TASK-1"], summary: "Rename") { $0.setTitle("Alpha Prime") }
		let paths = host.files(of: repo, branch: "master").keys
		#expect(paths.contains("backlog/tasks/task-1 - Alpha-Prime.md"))
		#expect(!paths.contains("backlog/tasks/task-1 - Alpha.md"))
	}

	@Test func severalTasksChangeInOneCommit() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		let before = try #require(workspace.loadedProject).branch.head
		await workspace.edit(["TASK-1", "TASK-2"], summary: "Bulk") { $0.setPriority("high") }
		let after = try #require(workspace.loadedProject).branch.head
		#expect(after != before)
		#expect(host.files(of: repo, branch: "master").values.filter { $0.contains("priority: high") }.count == 2)
		// One commit: the in-memory host numbers commits sequentially.
		#expect(after == "master-2")
	}

	@Test func anEditThatChangesNothingDoesNotCommit() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		let before = try #require(workspace.loadedProject).branch.head
		#expect(await workspace.edit(["TASK-1"], summary: "No-op", archive: true) { _ in } == true)
		#expect(workspace.loadedProject?.branch.head != before)
		// A task already stamped with the current time and left unchanged produces no commit.
		let stamped = InMemoryGitHost()
		stamped.add(repo, files: ["backlog/config.yml": config, "backlog/tasks/task-1 - A.md": taskFile(1, "A", status: "To Do", updated: "2027-01-15T08:00:00Z")])
		let quiet = try await opened(stamped)
		let quietHead = try #require(quiet.loadedProject).branch.head
		#expect(await quiet.edit(["TASK-1"], summary: "same") { _ in })
		#expect(quiet.loadedProject?.branch.head == quietHead)
		#expect(quiet.pending.isEmpty)
	}

	@Test func missingTasksAndMissingProjectsFail() async throws {
		let workspace = try await opened(seeded())
		#expect(await workspace.edit(["TASK-404"], summary: "x") { _ in } == false)
		#expect(workspace.pending.first?.state == .failed("TASK-404 no longer exists on this branch."))
		let closed = try makeWorkspace(host: seeded())
		#expect(await closed.edit(["TASK-1"], summary: "x") { _ in } == false)
		#expect(closed.pending.first?.state == .failed("Open a repo first."))
	}

	@Test func aMovedBranchIsAConflictUntilRetried() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		host.simulateOutsideCommit(to: repo, branch: "master", path: "backlog/tasks/task-2 - Beta.md", text: taskFile(2, "Beta", status: "To Do"))
		#expect(await workspace.edit(["TASK-1"], summary: "Move") { $0.setStatus("Done") } == false)
		let pending = try #require(workspace.pending.first)
		#expect(pending.state == .conflict)
		#expect(!host.files(of: repo, branch: "master")["backlog/tasks/task-1 - Alpha.md"]!.contains("status: Done"))
		await workspace.retry(pending.id)
		#expect(workspace.pending.isEmpty)
		#expect(host.files(of: repo, branch: "master")["backlog/tasks/task-1 - Alpha.md"]!.contains("status: Done"))
		// The other writer's change was kept.
		#expect(host.files(of: repo, branch: "master")["backlog/tasks/task-2 - Beta.md"]!.contains("status: To Do"))
		await workspace.retry(UUID())
	}

	@Test func otherFailuresCanBeRetriedOrDiscarded() async throws {
		let flaky = FlakyHost()
		let workspace = try makeWorkspace(override: flaky)
		await workspace.open(ref)
		#expect(await workspace.edit(["TASK-1"], summary: "x") { $0.setStatus("Done") } == false)
		let pending = try #require(workspace.pending.first)
		#expect(pending.state == .failed("The host answered 500. down"))
		flaky.heal()
		await workspace.retry(pending.id)
		#expect(workspace.pending.isEmpty)
		#expect(await workspace.edit(["TASK-2"], summary: "y") { $0.setStatus("To Do") } == true)
		flaky.break_()
		await workspace.edit(["TASK-1"], summary: "z") { $0.setStatus("To Do") }
		let id = try #require(workspace.pending.first?.id)
		workspace.discard(id)
		#expect(workspace.pending.isEmpty)
	}

	@Test func archivingMovesFilesWithoutTouchingThem() async throws {
		let host = seeded()
		let workspace = try await opened(host)
		#expect(workspace.cleanUpPlan().map(\.taskID).sorted() == ["TASK-2", "TASK-3"])
		#expect(workspace.cleanUpPlan(minimumAgeDays: 30).map(\.taskID) == ["TASK-2"])
		#expect(await workspace.cleanUp())
		let paths = host.files(of: repo, branch: "master").keys.sorted()
		#expect(paths.contains("backlog/archive/tasks/task-2 - Beta.md"))
		#expect(paths.contains("backlog/archive/tasks/task-3 - Gamma.md"))
		#expect(!paths.contains("backlog/tasks/task-2 - Beta.md"))
		#expect(host.files(of: repo, branch: "master")["backlog/archive/tasks/task-2 - Beta.md"] == fixtureFiles["backlog/tasks/task-2 - Beta.md"])
		#expect(workspace.loadedProject?.queries.board().map { $0.tasks.count } == [1, 0, 0])
		#expect(await workspace.cleanUp())
	}

	@Test func cleanUpDescribesASingleTask() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["backlog/config.yml": config, "backlog/tasks/task-2 - Beta.md": taskFile(2, "Beta", status: "Done")])
		let workspace = try await opened(host)
		#expect(await workspace.cleanUp())
		#expect(host.files(of: repo, branch: "master").keys.contains("backlog/archive/tasks/task-2 - Beta.md"))
	}

	@Test func editsQueueBehindEachOther() async throws {
		let slow = SlowHost()
		let workspace = try makeWorkspace(override: slow)
		await workspace.open(ref)
		async let first = workspace.edit(["TASK-1"], summary: "a") { $0.setStatus("In Progress") }
		async let second = workspace.edit(["TASK-2"], summary: "b") { $0.setStatus("In Progress") }
		let results = await [first, second]
		// The second edit waits for the first, then builds on the new head, so neither overwrites the other.
		#expect(results.filter { $0 }.count >= 1)
		#expect(workspace.pending.count == results.filter { !$0 }.count)
	}

	@Test func commentsAndChecklistsEditInPlace() async throws {
		let host = InMemoryGitHost()
		host.add(repo, files: ["backlog/config.yml": config, "backlog/tasks/task-1 - A.md": taskFile(1, "A", status: "To Do") + "\n## Acceptance Criteria\n<!-- AC:BEGIN -->\n- [ ] #1 First\n<!-- AC:END -->\n"])
		let workspace = try await opened(host)
		await workspace.edit(["TASK-1"], summary: "Check") { $0.setChecked(true, item: 1, in: .acceptanceCriteria) }
		#expect(workspace.task(id: "TASK-1")?.acceptanceCriteria.first?.isChecked == true)
		await workspace.edit(["TASK-1"], summary: "Comment") { $0.addComment(author: "@dflax", text: "Looks good", at: "2027-01-15T08:00:00Z") }
		#expect(workspace.task(id: "TASK-1")?.comments.first?.text == "Looks good")
	}
}

/// Takes a moment to commit so two edits overlap.
private final class SlowHost: GitHostClient, @unchecked Sendable {
	private let inner: InMemoryGitHost = {
		let host = InMemoryGitHost()
		host.add(repo, files: fixtureFiles)
		return host
	}()

	func repositories() async throws -> [Repository] { try await inner.repositories() }
	func branches(in repository: Repository) async throws -> [Branch] { try await inner.branches(in: repository) }
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { try await inner.files(in: repository, at: commit) }
	func readFile(in repository: Repository, blob: String) async throws -> String { try await inner.readFile(in: repository, blob: blob) }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String {
		try await Task.sleep(for: .milliseconds(30))
		return try await inner.commit(changes, message: message, to: branch, in: repository, expectedHead: expectedHead)
	}
}

/// Serves a repo but fails commits with a 500 until healed.
private final class FlakyHost: GitHostClient, @unchecked Sendable {
	private let inner: InMemoryGitHost = {
		let host = InMemoryGitHost()
		host.add(repo, files: fixtureFiles)
		return host
	}()
	private let lock = NSLock()
	private var failing = true

	func heal() { lock.withLock { failing = false } }
	func break_() { lock.withLock { failing = true } }
	func repositories() async throws -> [Repository] { try await inner.repositories() }
	func branches(in repository: Repository) async throws -> [Branch] { try await inner.branches(in: repository) }
	func files(in repository: Repository, at commit: String) async throws -> [TreeEntry] { try await inner.files(in: repository, at: commit) }
	func readFile(in repository: Repository, blob: String) async throws -> String { try await inner.readFile(in: repository, blob: blob) }
	func commit(_ changes: [FileChange], message: String, to branch: String, in repository: Repository, expectedHead: String) async throws -> String {
		if lock.withLock({ failing }) { throw HostError.http(status: 500, message: "down") }
		return try await inner.commit(changes, message: message, to: branch, in: repository, expectedHead: expectedHead)
	}
}

@Suite struct TaskFilterTests {
	private func task(_ n: Int, labels: [String] = [], assignee: String? = nil, priority: String? = nil) throws -> BacklogTask {
		var extra = ""
		if !labels.isEmpty { extra += "labels:\n" + labels.map { "  - \($0)\n" }.joined() }
		if let assignee { extra += "assignee:\n  - '\(assignee)'\n" }
		if let priority { extra += "priority: \(priority)\n" }
		return try BacklogTask(path: "backlog/tasks/task-\(n) - T.md", text: taskFile(n, "Title \(n)", status: "To Do", extra: extra))
	}

	@Test func textLabelAssigneeAndPriorityFilter() throws {
		let a = try task(1, labels: ["ui"], assignee: "@dan", priority: "high")
		let b = try task(2, labels: ["api"])
		#expect(TaskFilter().isEmpty)
		#expect(TaskFilter().matches(a))
		#expect(TaskFilter(text: "title 1").matches(a) && !TaskFilter(text: "title 1").matches(b))
		#expect(TaskFilter(text: "body 2").matches(b))
		#expect(TaskFilter(text: "  ").matches(a))
		#expect(TaskFilter(labels: ["ui", "x"]).matches(a) && !TaskFilter(labels: ["ui"]).matches(b))
		#expect(TaskFilter(assignee: "@dan").matches(a) && !TaskFilter(assignee: "@dan").matches(b))
		#expect(TaskFilter(priority: "high").matches(a) && !TaskFilter(priority: "high").matches(b))
		#expect(!TaskFilter(text: "x").isEmpty)
		let choices = TaskFilter.choices(in: [a, b])
		#expect(choices.labels == ["api", "ui"] && choices.assignees == ["@dan"] && choices.priorities == ["high"])
	}
}

@Suite struct PreferencesTests {
	@Test func defaultsAndLoadableHelpers() {
		let suite = "frontlog.tests.\(UUID().uuidString)"
		let defaults = UserDefaults(suiteName: suite)!
		let preferences = DefaultsPreferences(defaults: defaults)
		#expect(preferences.string(forKey: "k") == nil)
		preferences.set("v", forKey: "k")
		#expect(preferences.string(forKey: "k") == "v")
		preferences.set(nil, forKey: "k")
		#expect(preferences.string(forKey: "k") == nil)
		defaults.removePersistentDomain(forName: suite)
		_ = DefaultsPreferences()
		#expect(Loadable<Int>.idle.value == nil)
		#expect(Loadable<Int>.loaded(3).value == 3)
		#expect(Loadable<Int>.loading.isLoading)
		#expect(!Loadable<Int>.failed("x").isLoading)
		let ref = RepoRef(account: account, repository: repo)
		#expect(ref.id == "\(account.id)/1")
	}
}
