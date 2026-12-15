import Foundation

/// A task file move that Clean Up would make.
public struct ArchiveMove: Equatable, Sendable {
	public var taskID: String
	public var from: String
	public var to: String
}

/// Works out what `backlog cleanup` would do: archive tasks in the final status.
///
/// The CLI only runs interactively, so the app plans and commits the same moves itself.
public enum CleanupPlanner {
	/// Moves for active tasks in the final status, optionally only those not modified for `minimumAgeDays`.
	/// Age counts from `updated_date`, falling back to `created_date`.
	public static func plan(
		tasks: [BacklogTask],
		location: BacklogLocation,
		minimumAgeDays: Int = 0,
		now: Date
	) -> [ArchiveMove] {
		tasks.filter { !$0.isArchived && !$0.isDraft && $0.status == location.config.finalStatus }
			.filter { isOldEnough($0, days: minimumAgeDays, now: now) }
			.map { ArchiveMove(taskID: $0.id, from: $0.path, to: archivePath($0.path, location: location)) }
	}

	/// The archive path for a task file: the same file name under `archive/tasks`.
	public static func archivePath(_ path: String, location: BacklogLocation) -> String {
		location.archivedTasksDirectory + "/" + (path.split(separator: "/").last.map(String.init) ?? path)
	}

	private static func isOldEnough(_ task: BacklogTask, days: Int, now: Date) -> Bool {
		guard days > 0 else { return true }
		guard let stamp = task.updatedDate ?? task.createdDate, let date = parseTimestamp(stamp) else { return false }
		return now.timeIntervalSince(date) >= TimeInterval(days) * 86_400
	}

	/// Reads the CLI's `2026-12-15T14:03:07Z` timestamps and plain `2026-12-15` dates.
	static func parseTimestamp(_ text: String) -> Date? {
		let formatter = ISO8601DateFormatter()
		if let date = formatter.date(from: text) { return date }
		formatter.formatOptions = [.withFullDate]
		return formatter.date(from: text)
	}
}
