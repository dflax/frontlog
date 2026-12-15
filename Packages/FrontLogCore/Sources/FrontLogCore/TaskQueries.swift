import Foundation

/// Why a task is blocked.
public struct Blocker: Equatable, Sendable {
	/// The ID listed in `dependencies`.
	public var dependencyID: String
	/// The task it refers to, or nil when no such task exists.
	public var task: BacklogTask?
}

/// A checklist item that is still open, with the task it belongs to.
public struct ActionItem: Equatable, Sendable {
	public var task: BacklogTask
	public var section: BacklogSection
	public var item: ChecklistItem
}

/// Read-only views over a project's tasks. Tasks are the active ones, plus archived ones for dependency lookups.
public struct TaskQueries: Sendable {
	public var config: BacklogConfig
	public var tasks: [BacklogTask]

	public init(config: BacklogConfig, tasks: [BacklogTask]) {
		self.config = config
		self.tasks = tasks
	}

	private var activeTasks: [BacklogTask] { tasks.filter { !$0.isArchived && !$0.isDraft } }

	/// Tasks in the CLI's list order: by ordinal, then by ID number.
	static func sorted(_ tasks: [BacklogTask]) -> [BacklogTask] {
		tasks.sorted {
			switch ($0.ordinal, $1.ordinal) {
			case let (a?, b?) where a != b: return a < b
			case (_?, nil): return true
			case (nil, _?): return false
			default: return $0.idNumbers.lexicographicallyPrecedes($1.idNumbers)
			}
		}
	}

	/// Active tasks grouped by the configured statuses, in configured order. Tasks with an unlisted status
	/// are collected under their own status at the end.
	public func board() -> [(status: String, tasks: [BacklogTask])] {
		let active = activeTasks
		let unlisted = Set(active.map(\.status)).subtracting(config.statuses).sorted()
		return (config.statuses + unlisted).map { status in
			(status, Self.sorted(active.filter { $0.status == status }))
		}
	}

	public func isFinished(_ task: BacklogTask) -> Bool { task.status == config.finalStatus }

	private func task(withID id: String) -> BacklogTask? {
		tasks.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
	}

	/// Unfinished tasks that depend on something not yet in the final status. A dependency on a task that
	/// cannot be found also blocks, because it cannot be shown to be done.
	public func blocked() -> [(task: BacklogTask, blockers: [Blocker])] {
		Self.sorted(activeTasks).compactMap { candidate in
			guard !isFinished(candidate) else { return nil }
			let blockers = candidate.dependencies.compactMap { id -> Blocker? in
				let target = task(withID: id)
				if let target, isFinished(target) { return nil }
				return Blocker(dependencyID: id, task: target)
			}
			return blockers.isEmpty ? nil : (candidate, blockers)
		}
	}

	/// Unfinished tasks waiting on a person: assigned to `user`, or carrying one of the `markers` as a label.
	/// Comparison ignores case and a leading `@`.
	public func needsHuman(user: String?, markers: [String] = ["human"]) -> [BacklogTask] {
		func normal(_ text: String) -> String {
			text.trimmingCharacters(in: .whitespaces).drop { $0 == "@" }.lowercased()
		}
		let wantedMarkers = Set(markers.map(normal))
		let wantedUser = user.map(normal).flatMap { $0.isEmpty ? nil : $0 }
		return Self.sorted(activeTasks).filter { candidate in
			guard !isFinished(candidate) else { return false }
			let assigned = wantedUser.map { user in candidate.assignees.contains { normal($0) == user } } ?? false
			return assigned || candidate.labels.contains { wantedMarkers.contains(normal($0)) }
		}
	}

	/// Every unchecked acceptance criterion and Definition of Done item on unfinished tasks.
	public func actionItems() -> [ActionItem] {
		Self.sorted(activeTasks).filter { !isFinished($0) }.flatMap { task in
			[BacklogSection.acceptanceCriteria, .definitionOfDone].flatMap { section in
				task.document.checklist(section).filter { !$0.isChecked }.map { ActionItem(task: task, section: section, item: $0) }
			}
		}
	}
}
