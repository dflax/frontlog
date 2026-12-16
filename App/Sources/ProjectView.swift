import FrontLogCore
import SwiftUI

enum ProjectMode: String, CaseIterable, Identifiable {
	case board = "Board"
	case needsMe = "Needs me"
	case blocked = "Blocked"
	case actionItems = "Action items"
	var id: String { rawValue }
}

/// The middle column: the open repo's tasks in the shape chosen at the top.
struct ProjectView: View {
	@Environment(Workspace.self) private var workspace
	@Binding var selectedTask: String?

	var body: some View {
		Group {
			switch workspace.project {
			case .idle:
				ContentUnavailableView("Choose a repository", systemImage: "tray", description: Text("Pick one from the list to see its tasks."))
			case .loading:
				ProgressView("Loading backlog…")
			case .failed(let message):
				ContentUnavailableView {
					Label("Could not open this repo", systemImage: "exclamationmark.triangle")
				} description: {
					Text(message)
				} actions: {
					Button("Try again") { Task { await workspace.reload() } }
				}
			case .loaded(nil):
				ContentUnavailableView {
					Label("No Backlog.md project", systemImage: "questionmark.folder")
				} description: {
					Text("There is no backlog/config.yml on branch \(workspace.branches.first?.name ?? "this branch"). Run `backlog init` in the repo and push it, or pick another branch.")
				}
			case .loaded(.some(let project)):
				ProjectContent(project: project, selectedTask: $selectedTask)
			}
		}
		.navigationTitle(workspace.selection?.repository.fullName ?? "Front Log")
		#if os(iOS)
		.navigationBarTitleDisplayMode(.inline)
		#endif
		.toolbar {
			if workspace.selection != nil {
				ToolbarItem { BranchMenu() }
				ToolbarItem {
					Button("Refresh", systemImage: "arrow.clockwise") { Task { await workspace.reload() } }
						.accessibilityIdentifier("refresh")
				}
			}
		}
	}
}

struct BranchMenu: View {
	@Environment(Workspace.self) private var workspace

	var body: some View {
		let current = workspace.loadedProject?.branch.name
		Menu {
			ForEach(workspace.branches) { branch in
				Button {
					Task { await workspace.select(branch: branch.name) }
				} label: {
					if branch.name == current { Label(branch.name, systemImage: "checkmark") } else { Text(branch.name) }
				}
			}
		} label: {
			Label(current ?? "Branch", systemImage: "arrow.triangle.branch")
		}
		.accessibilityIdentifier("branch-menu")
	}
}

private struct ProjectContent: View {
	@Environment(Workspace.self) private var workspace
	let project: BacklogProject
	@Binding var selectedTask: String?
	@State private var mode = ProjectMode.board
	@State private var filter = TaskFilter()
	@State private var isSelecting = false
	@State private var picked: Set<String> = []
	@State private var confirmingCleanUp = false
	@State private var confirmingArchive = false
	@State private var creating = false

	private var queries: TaskQueries { project.queries }

	var body: some View {
		VStack(spacing: 0) {
			Picker("View", selection: $mode) {
				ForEach(ProjectMode.allCases) { Text($0.rawValue).tag($0) }
			}
			.pickerStyle(.segmented)
			.padding([.horizontal, .top])
			.accessibilityIdentifier("mode-picker")

			PendingBanner()
			list
			footer
		}
		.searchable(text: $filter.text, prompt: "Search tasks")
		.sheet(isPresented: $creating) { NewTaskView { selectedTask = $0 } }
		.toolbar {
			ToolbarItem { filterMenu }
			if mode == .board {
				ToolbarItem {
					Menu {
						Button(isSelecting ? "Done selecting" : "Select tasks", systemImage: "checkmark.circle") {
							isSelecting.toggle()
							picked = []
						}
						Button("Clean up", systemImage: "archivebox") { confirmingCleanUp = true }
							.disabled(workspace.cleanUpPlan().isEmpty)
					} label: {
						Label("Actions", systemImage: "ellipsis.circle")
					}
					.accessibilityIdentifier("board-actions")
				}
			}
		}
		.confirmationDialog(
			"Archive \(workspace.cleanUpPlan().count) completed task(s)?",
			isPresented: $confirmingCleanUp, titleVisibility: .visible
		) {
			Button("Archive in one commit") { Task { await workspace.cleanUp() } }
		} message: {
			Text("Tasks in the final status move to the archive. Nothing is deleted.")
		}
		.confirmationDialog("Archive \(picked.count) task(s)?", isPresented: $confirmingArchive, titleVisibility: .visible) {
			Button("Archive") {
				let ids = picked.sorted()
				Task { await workspace.edit(ids, summary: "Archive \(ids.count) task(s)", archive: true) { _ in } }
				picked = []
				isSelecting = false
			}
		}
	}

	private var filterMenu: some View {
		let choices = TaskFilter.choices(in: project.tasks)
		return Menu {
			if !choices.labels.isEmpty {
				Menu("Label") {
					ForEach(choices.labels, id: \.self) { label in
						Toggle(label, isOn: Binding(
							get: { filter.labels.contains(label) },
							set: { if $0 { filter.labels.insert(label) } else { filter.labels.remove(label) } }
						))
					}
				}
			}
			if !choices.assignees.isEmpty {
				Picker("Assignee", selection: $filter.assignee) {
					Text("Anyone").tag(String?.none)
					ForEach(choices.assignees, id: \.self) { Text($0).tag(String?.some($0)) }
				}
			}
			if !choices.priorities.isEmpty {
				Picker("Priority", selection: $filter.priority) {
					Text("Any").tag(String?.none)
					ForEach(choices.priorities, id: \.self) { Text($0).tag(String?.some($0)) }
				}
			}
			Button("Clear filters", role: .destructive) { filter = TaskFilter() }.disabled(filter.isEmpty)
		} label: {
			Label("Filter", systemImage: filter.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
		}
		.accessibilityIdentifier("filter-menu")
	}

	@ViewBuilder private var list: some View {
		switch mode {
		case .board: boardList
		case .needsMe: needsMeList
		case .blocked: blockedList
		case .actionItems: actionItemList
		}
	}

	private var rowSelection: Binding<String?> {
		Binding(
			get: { isSelecting ? nil : selectedTask },
			set: { id in
				guard let id else { return }
				if isSelecting {
					if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
				} else {
					selectedTask = id
				}
			}
		)
	}

	private var boardList: some View {
		List(selection: rowSelection) {
			ForEach(queries.board(), id: \.status) { column in
				let tasks = column.tasks.filter(filter.matches)
				if !tasks.isEmpty {
					Section("\(column.status) · \(tasks.count)") {
						ForEach(tasks, id: \.id) { task in
							TaskRow(task: task, isPicked: isSelecting ? picked.contains(task.id) : nil).tag(task.id)
						}
					}
				}
			}
			if !project.drafts.isEmpty && filter.isEmpty {
				Section("Drafts · \(project.drafts.count)") {
					ForEach(project.drafts, id: \.id) { TaskRow(task: $0, isPicked: nil).tag($0.id) }
				}
			}
			if !project.skipped.isEmpty {
				Section("Skipped") {
					ForEach(project.skipped, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
				}
			}
		}
		.accessibilityIdentifier("board")
		.overlay {
			if queries.board().allSatisfy({ $0.tasks.filter(filter.matches).isEmpty }) {
				ContentUnavailableView(filter.isEmpty ? "No tasks yet" : "No matches", systemImage: "checklist")
			}
		}
		.toolbar {
			if isSelecting {
				ToolbarItemGroup(placement: bulkPlacement) {
					Menu("Set status") {
						ForEach(project.location.config.statuses, id: \.self) { status in
							Button(status) { bulk("Set status to \(status)") { $0.setStatus(status) } }
						}
					}
					Menu("Set priority") {
						ForEach(["high", "medium", "low"], id: \.self) { priority in
							Button(priority.capitalized) { bulk("Set priority to \(priority)") { $0.setPriority(priority) } }
						}
					}
					Button("Archive", systemImage: "archivebox") { confirmingArchive = true }
				}
			}
		}
	}

	private var bulkPlacement: ToolbarItemPlacement {
		#if os(iOS)
		.bottomBar
		#else
		.automatic
		#endif
	}

	private func bulk(_ summary: String, _ mutate: @escaping @MainActor @Sendable (inout BacklogTask) -> Void) {
		let ids = picked.sorted()
		guard !ids.isEmpty else { return }
		Task { await workspace.edit(ids, summary: "\(summary) on \(ids.count) task(s)", mutate) }
		picked = []
		isSelecting = false
	}

	private var needsMeList: some View {
		let tasks = queries.needsHuman(user: workspace.myName, markers: workspace.humanMarkers).filter(filter.matches)
		return List(selection: $selectedTask) {
			ForEach(tasks, id: \.id) { TaskRow(task: $0, isPicked: nil).tag($0.id) }
		}
		.accessibilityIdentifier("needs-me")
		.overlay {
			if tasks.isEmpty {
				ContentUnavailableView(
					"Nothing waiting on you", systemImage: "person.crop.circle.badge.checkmark",
					description: Text("Tasks assigned to \(workspace.myName ?? "you") or labelled \(workspace.humanMarkers.joined(separator: ", ")) appear here.")
				)
			}
		}
	}

	private var blockedList: some View {
		let blocked = queries.blocked().filter { filter.matches($0.task) }
		return List(selection: $selectedTask) {
			ForEach(blocked, id: \.task.id) { entry in
				VStack(alignment: .leading, spacing: 4) {
					TaskRow(task: entry.task, isPicked: nil)
					ForEach(entry.blockers, id: \.dependencyID) { blocker in
						Label(
							blocker.task.map { "Waiting on \($0.id): \($0.title) (\($0.status))" } ?? "Waiting on \(blocker.dependencyID), which was not found",
							systemImage: "hand.raised"
						)
						.font(.caption).foregroundStyle(.secondary)
					}
				}
				.tag(entry.task.id)
			}
		}
		.accessibilityIdentifier("blocked")
		.overlay {
			if blocked.isEmpty { ContentUnavailableView("Nothing is blocked", systemImage: "checkmark.seal") }
		}
	}

	private var actionItemList: some View {
		let items = queries.actionItems().filter { filter.matches($0.task) }
		let grouped = Dictionary(grouping: items, by: { $0.task.id })
		let order = items.map(\.task.id).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
		return List {
			ForEach(order, id: \.self) { id in
				if let entries = grouped[id], let task = entries.first?.task {
					Section {
						ForEach(entries, id: \.item.index) { entry in
							Button {
								check(entry)
							} label: {
								Label(entry.item.text, systemImage: "circle")
							}
							.buttonStyle(.plain)
						}
					} header: {
						Button("\(task.id) · \(task.title)") { selectedTask = task.id }.buttonStyle(.plain)
					}
				}
			}
		}
		.accessibilityIdentifier("action-items")
		.overlay {
			if items.isEmpty { ContentUnavailableView("No open action items", systemImage: "checkmark.circle") }
		}
	}

	private func check(_ entry: ActionItem) {
		let (id, section, number) = (entry.task.id, entry.section, entry.item.index)
		Task { await workspace.edit([id], summary: "Check item #\(number) on \(id)") { $0.setChecked(true, item: number, in: section) } }
	}

	@ViewBuilder private var footer: some View {
		HStack {
			// Not in the toolbar: on a narrow iPad it would push the Actions menu into the overflow.
			Button("New task", systemImage: "plus") { creating = true }
				.accessibilityIdentifier("new-task")
			if let synced = workspace.lastSync {
				Text("Synced \(synced.formatted(.relative(presentation: .named)))")
			}
			Spacer()
			Text(project.branch.name)
		}
		.font(.caption).foregroundStyle(.secondary).padding(.horizontal).padding(.vertical, 6)
	}
}

struct TaskRow: View {
	let task: BacklogTask
	let isPicked: Bool?

	var body: some View {
		HStack(alignment: .top) {
			if let isPicked {
				Image(systemName: isPicked ? "checkmark.circle.fill" : "circle").foregroundStyle(isPicked ? Color.accentColor : .secondary)
			}
			VStack(alignment: .leading, spacing: 2) {
				Text(task.title).font(.body)
				HStack(spacing: 6) {
					Text(task.id).monospaced()
					if let priority = task.priority { Text(priority.capitalized) }
					ForEach(task.labels, id: \.self) { Text("#\($0)") }
					if !task.assignees.isEmpty { Text(task.assignees.joined(separator: ", ")) }
				}
				.font(.caption).foregroundStyle(.secondary)
			}
		}
		.accessibilityElement(children: .combine)
		.accessibilityIdentifier("task-\(task.id)")
	}
}

/// Edits that have not landed yet, with a way to retry or drop each.
struct PendingBanner: View {
	@Environment(Workspace.self) private var workspace

	var body: some View {
		ForEach(workspace.pending) { edit in
			VStack(alignment: .leading, spacing: 6) {
				switch edit.state {
				case .saving:
					Label("Saving: \(edit.summary)", systemImage: "arrow.up.circle")
				case .conflict:
					Label("The branch changed while you were editing. Retry applies \"\(edit.summary)\" on top of the latest version.", systemImage: "exclamationmark.triangle")
				case .failed(let message):
					Label("Not saved: \(message)", systemImage: "xmark.octagon")
				}
				if edit.state != .saving {
					HStack {
						Button("Retry") { Task { await workspace.retry(edit.id) } }
						Button("Discard", role: .destructive) { workspace.discard(edit.id) }
					}
				}
			}
			.font(.callout)
			.padding(10)
			.frame(maxWidth: .infinity, alignment: .leading)
			.background(.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
			.padding([.horizontal, .top])
			.accessibilityIdentifier("pending-edit")
		}
	}
}
