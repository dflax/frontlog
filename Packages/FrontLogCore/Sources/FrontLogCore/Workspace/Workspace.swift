import Foundation
import Observation

/// A change waiting to be pushed, or one that could not be.
public struct PendingEdit: Identifiable, Sendable {
	public enum State: Equatable, Sendable {
		case saving
		/// The branch moved since the task was read. Retrying applies the change on top of the latest files.
		case conflict
		case failed(String)
	}

	public let id: UUID
	public var summary: String
	public var taskIDs: [String]
	public var state: State
	var archive: Bool
	var mutate: @MainActor @Sendable (inout BacklogTask) -> Void

	init(summary: String, taskIDs: [String], archive: Bool, mutate: @escaping @MainActor @Sendable (inout BacklogTask) -> Void) {
		id = UUID()
		self.summary = summary
		self.taskIDs = taskIDs
		state = .saving
		self.archive = archive
		self.mutate = mutate
	}
}

/// Everything the screens show: signed-in repos, the open project, edits in flight and settings.
@MainActor @Observable
public final class Workspace {
	public let accounts: AccountManager
	public private(set) var repositories: [String: Loadable<[Repository]>] = [:]
	public private(set) var selection: RepoRef?
	public private(set) var branches: [Branch] = []
	public private(set) var project: Loadable<BacklogProject?> = .idle
	public private(set) var lastSync: Date?
	public private(set) var pending: [PendingEdit] = []

	private let preferences: any Preferences
	private let now: @Sendable () -> Date
	private let clientOverride: (@MainActor (Account) -> (any GitHostClient)?)?
	private var saving = false

	public init(
		accounts: AccountManager,
		preferences: any Preferences,
		now: @escaping @Sendable () -> Date = { Date() },
		clientOverride: (@MainActor (Account) -> (any GitHostClient)?)? = nil
	) {
		self.accounts = accounts
		self.preferences = preferences
		self.now = now
		self.clientOverride = clientOverride
	}

	private func client(for account: Account) -> (any GitHostClient)? {
		clientOverride?(account) ?? accounts.client(for: account)
	}

	// MARK: Settings

	/// Labels that mark a task as waiting on a person. Comma separated in settings.
	public var humanMarkerText: String {
		get { preferences.string(forKey: "humanMarker") ?? "human" }
		set { preferences.set(newValue, forKey: "humanMarker") }
	}

	public var humanMarkers: [String] {
		humanMarkerText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
	}

	/// Who "me" is for Needs Me: the account login unless the person set another name.
	public var myName: String? {
		let custom = preferences.string(forKey: "myName")
		return custom?.isEmpty == false ? custom : selection?.account.login
	}

	public func setMyName(_ name: String) { preferences.set(name, forKey: "myName") }

	// MARK: Repositories

	public func loadRepositories(for account: Account) async {
		guard let client = client(for: account) else { return }
		repositories[account.id] = .loading
		do {
			repositories[account.id] = .loaded(try await client.repositories())
		} catch {
			repositories[account.id] = .failed(Self.message(error))
		}
	}

	public func loadAllRepositories() async {
		for account in accounts.accounts { await loadRepositories(for: account) }
	}

	/// Signs out and forgets everything cached for the account.
	public func signOut(_ account: Account) throws {
		try accounts.signOut(account)
		repositories[account.id] = nil
		if selection?.account == account { close() }
	}

	// MARK: Opening a project

	private func branchKey(_ ref: RepoRef) -> String { "branch:\(ref.id)" }

	public func open(_ ref: RepoRef) async {
		selection = ref
		branches = []
		project = .loading
		pending = []
		guard let client = client(for: ref.account) else {
			project = .failed("Sign in again to open this repo.")
			return
		}
		do {
			branches = try await client.branches(in: ref.repository)
			let remembered = preferences.string(forKey: branchKey(ref))
			let choice = [remembered, ref.repository.defaultBranch].compactMap { $0 }.lazy
				.compactMap { name in self.branches.first { $0.name == name } }.first ?? branches.first
			guard let choice else {
				project = .loaded(nil)
				return
			}
			await loadProject(branch: choice, client: client, ref: ref)
		} catch {
			project = .failed(Self.message(error))
		}
	}

	public func select(branch name: String) async {
		guard let ref = selection, let client = client(for: ref.account),
			let branch = branches.first(where: { $0.name == name }) else { return }
		preferences.set(name, forKey: branchKey(ref))
		project = .loading
		pending = []
		await loadProject(branch: branch, client: client, ref: ref)
	}

	/// Fetches the latest from the host, keeping the chosen branch.
	public func reload() async {
		guard let ref = selection, let client = client(for: ref.account) else { return }
		let name = project.value??.branch.name ?? preferences.string(forKey: branchKey(ref)) ?? ref.repository.defaultBranch
		do {
			branches = try await client.branches(in: ref.repository)
			guard let branch = branches.first(where: { $0.name == name }) else {
				project = .failed("The branch \(name) no longer exists.")
				return
			}
			await loadProject(branch: branch, client: client, ref: ref)
		} catch {
			project = .failed(Self.message(error))
		}
	}

	private func loadProject(branch: Branch, client: any GitHostClient, ref: RepoRef) async {
		do {
			project = .loaded(try await BacklogLoader.load(client: client, repository: ref.repository, branch: branch))
			lastSync = now()
		} catch {
			project = .failed(Self.message(error))
		}
	}

	public func close() {
		selection = nil
		branches = []
		project = .idle
		pending = []
	}

	public var loadedProject: BacklogProject? { project.value.flatMap { $0 } }

	public func task(id: String) -> BacklogTask? {
		loadedProject?.tasks.first { $0.id == id }
	}

	// MARK: Editing

	/// Changes tasks and pushes the result as one commit. Failures stay in `pending` for retry or discard.
	/// - Returns: true when the commit landed.
	@discardableResult
	public func edit(
		_ taskIDs: [String], summary: String, archive: Bool = false,
		_ mutate: @escaping @MainActor @Sendable (inout BacklogTask) -> Void
	) async -> Bool {
		let edit = PendingEdit(summary: summary, taskIDs: taskIDs, archive: archive, mutate: mutate)
		pending.append(edit)
		return await run(edit.id)
	}

	/// Tasks Clean Up would archive: those in the final status, optionally untouched for `minimumAgeDays`.
	public func cleanUpPlan(minimumAgeDays: Int = 0) -> [ArchiveMove] {
		guard let project = loadedProject else { return [] }
		return CleanupPlanner.plan(tasks: project.tasks, location: project.location, minimumAgeDays: minimumAgeDays, now: now())
	}

	/// Archives everything in the cleanup plan in one commit.
	@discardableResult
	public func cleanUp(minimumAgeDays: Int = 0) async -> Bool {
		let moves = cleanUpPlan(minimumAgeDays: minimumAgeDays)
		guard !moves.isEmpty else { return true }
		return await edit(moves.map(\.taskID), summary: "Archive \(moves.count) completed task\(moves.count == 1 ? "" : "s")", archive: true) { _ in }
	}

	public func retry(_ id: UUID) async {
		guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
		pending[index].state = .saving
		await reload()
		await run(id)
	}

	public func discard(_ id: UUID) {
		pending.removeAll { $0.id == id }
	}

	private func setState(_ id: UUID, _ state: PendingEdit.State) {
		if let index = pending.firstIndex(where: { $0.id == id }) { pending[index].state = state }
	}

	private func run(_ id: UUID) async -> Bool {
		while saving { await Task.yield() }
		saving = true
		defer { saving = false }
		guard let edit = pending.first(where: { $0.id == id }), let ref = selection,
			let client = client(for: ref.account), var current = loadedProject else {
			setState(id, .failed("Open a repo first."))
			return false
		}
		let stamp = ISO8601DateFormatter().string(from: now())
		var changes: [FileChange] = []
		var updated: [BacklogTask] = []
		for taskID in edit.taskIDs {
			guard let original = current.tasks.first(where: { $0.id == taskID }) else {
				setState(id, .failed("\(taskID) no longer exists on this branch."))
				return false
			}
			var task = original
			edit.mutate(&task)
			if edit.archive {
				task.move(to: CleanupPlanner.archivePath(original.path, location: current.location))
			} else {
				task.touch(stamp)
			}
			if task.path != original.path {
				changes += [.delete(path: original.path), .create(path: task.path, text: task.fileText)]
			} else if task.fileText != original.fileText {
				changes.append(.update(path: task.path, text: task.fileText))
			}
			updated.append(task)
		}
		guard !changes.isEmpty else {
			discard(id)
			return true
		}
		do {
			let head = try await client.commit(
				changes, message: edit.summary, to: current.branch.name, in: ref.repository, expectedHead: current.branch.head
			)
			current.branch.head = head
			for task in updated {
				current.tasks.removeAll { $0.id == task.id }
				current.tasks.append(task)
			}
			project = .loaded(current)
			lastSync = now()
			discard(id)
			return true
		} catch HostError.conflict {
			setState(id, .conflict)
			return false
		} catch {
			setState(id, .failed(Self.message(error)))
			return false
		}
	}

	static func message(_ error: any Error) -> String {
		switch error as? HostError {
		case .unauthorized?: "Your sign-in expired. Sign in again."
		case .notFound?: "Not found. The repo or branch may have been removed, or the app may not have access."
		case .rateLimited?: "The host is rate limiting requests. Try again in a few minutes."
		case .conflict?: "The branch changed. Reload and try again."
		case .http(let status, let text)?: "The host answered \(status). \(text)"
		case .malformedResponse?: "The host sent something unexpected."
		case .signInFailed(let text)?: text
		case nil: error.localizedDescription
		}
	}
}
