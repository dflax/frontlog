import FrontLogCore
import SwiftUI

struct TaskDetailView: View {
	@Environment(Workspace.self) private var workspace
	let taskID: String?
	@Binding var selectedTask: String?
	@State private var editing = false
	@State private var commenting = false

	var body: some View {
		Group {
			if let taskID, let task = workspace.task(id: taskID), let project = workspace.loadedProject {
				ScrollView {
					VStack(alignment: .leading, spacing: 18) {
						header(task, project: project)
						markdownSection("Description", task.description)
						checklist("Acceptance criteria", task.acceptanceCriteria, section: .acceptanceCriteria, task: task)
						checklist("Definition of done", task.definitionOfDone, section: .definitionOfDone, task: task)
						markdownSection("Implementation plan", task.plan)
						markdownSection("Implementation notes", task.notes)
						markdownSection("Final summary", task.finalSummary)
						dependencies(task, project: project)
						comments(task)
					}
					.padding()
					.frame(maxWidth: .infinity, alignment: .leading)
				}
				.navigationTitle(task.id)
				.toolbar {
					ToolbarItem { Button("Edit", systemImage: "pencil") { editing = true }.accessibilityIdentifier("edit-task") }
				}
				.sheet(isPresented: $editing) { TaskEditView(task: task, statuses: project.location.config.statuses) }
				.sheet(isPresented: $commenting) { CommentSheet(taskID: task.id) }
			} else {
				ContentUnavailableView("No task selected", systemImage: "checklist", description: Text("Choose a task to read or edit it."))
			}
		}
	}

	private func header(_ task: BacklogTask, project: BacklogProject) -> some View {
		VStack(alignment: .leading, spacing: 8) {
			Text(task.title).font(.title2.bold()).accessibilityIdentifier("task-title")
			HStack {
				if task.isDraft {
					Label("Draft", systemImage: "doc.badge.ellipsis")
					Button("Promote to task", systemImage: "arrow.up.doc") { promote(task) }
						.buttonStyle(.bordered)
						.accessibilityIdentifier("promote-draft")
				} else {
				Menu {
					ForEach(project.location.config.statuses, id: \.self) { status in
						Button(status) { Task { await workspace.edit([task.id], summary: "Move \(task.id) to \(status)") { $0.setStatus(status) } } }
					}
				} label: {
					Label(task.status, systemImage: "circle.dotted")
				}
				.buttonStyle(.bordered)
				.accessibilityIdentifier("status-menu")
				}
				if let priority = task.priority { Label(priority.capitalized, systemImage: "flag") }
				if task.isArchived { Label("Archived", systemImage: "archivebox") }
			}
			if !task.assignees.isEmpty { Label(task.assignees.joined(separator: ", "), systemImage: "person") }
			if !task.labels.isEmpty { Label(task.labels.map { "#\($0)" }.joined(separator: " "), systemImage: "tag") }
			if let milestone = task.milestone { Label(milestone, systemImage: "flag.checkered") }
			if let due = task.dueDate { Label("Due \(due)", systemImage: "calendar") }
			if let parent = task.parentID { Button("Parent \(parent)", systemImage: "arrow.up.left") { selectedTask = parent } }
		}
		.font(.callout)
	}

	private func promote(_ draft: BacklogTask) {
		Task {
			if let id = try? await workspace.promote(draft: draft.id) { selectedTask = id }
		}
	}

	@ViewBuilder private func markdownSection(_ title: String, _ text: String) -> some View {
		if !text.isEmpty {
			VStack(alignment: .leading, spacing: 6) {
				Text(title).font(.headline)
				MarkdownText(text)
			}
		}
	}

	@ViewBuilder private func checklist(_ title: String, _ items: [ChecklistItem], section: BacklogSection, task: BacklogTask) -> some View {
		if !items.isEmpty {
			VStack(alignment: .leading, spacing: 6) {
				Text(title).font(.headline)
				ForEach(items, id: \.index) { item in
					Button {
						let (id, number, checked) = (task.id, item.index, !item.isChecked)
						Task {
							await workspace.edit([id], summary: "\(checked ? "Check" : "Uncheck") item #\(number) on \(id)") {
								$0.setChecked(checked, item: number, in: section)
							}
						}
					} label: {
						Label {
							Text(item.text).multilineTextAlignment(.leading)
						} icon: {
							Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
								.foregroundStyle(item.isChecked ? Color.accentColor : .secondary)
						}
					}
					.buttonStyle(.plain)
					.accessibilityIdentifier("check-\(item.index)")
				}
			}
		}
	}

	@ViewBuilder private func dependencies(_ task: BacklogTask, project: BacklogProject) -> some View {
		if !task.dependencies.isEmpty {
			VStack(alignment: .leading, spacing: 6) {
				Text("Depends on").font(.headline)
				ForEach(task.dependencies, id: \.self) { id in
					let target = project.tasks.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
					Button {
						if let target { selectedTask = target.id }
					} label: {
						Label(target.map { "\($0.id): \($0.title) (\($0.status))" } ?? "\(id) (not found)", systemImage: "link")
					}
					.disabled(target == nil)
				}
			}
		}
	}

	private func comments(_ task: BacklogTask) -> some View {
		VStack(alignment: .leading, spacing: 8) {
			HStack {
				Text("Comments").font(.headline)
				Spacer()
				Button("Add comment", systemImage: "text.bubble") { commenting = true }
					.accessibilityIdentifier("add-comment")
			}
			ForEach(Array(task.comments.enumerated()), id: \.offset) { _, comment in
				VStack(alignment: .leading, spacing: 2) {
					Text("\(comment.author) · \(comment.created)").font(.caption).foregroundStyle(.secondary)
					MarkdownText(comment.text)
				}
			}
		}
	}
}

/// Renders markdown inline styling (bold, italics, code, links), keeping paragraphs and line breaks.
struct MarkdownText: View {
	private let text: String

	init(_ text: String) { self.text = text }

	var body: some View {
		let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
		Text((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
			.textSelection(.enabled)
			.frame(maxWidth: .infinity, alignment: .leading)
	}
}

struct CommentSheet: View {
	@Environment(Workspace.self) private var workspace
	@Environment(\.dismiss) private var dismiss
	let taskID: String
	@State private var text = ""

	var body: some View {
		NavigationStack {
			TextEditor(text: $text)
				.padding()
				.navigationTitle("New comment")
				#if os(iOS)
				.navigationBarTitleDisplayMode(.inline)
				#endif
				.toolbar {
					ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
					ToolbarItem(placement: .confirmationAction) {
						Button("Post") {
							let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
							let author = "@" + (workspace.myName ?? "me")
							let stamp = ISO8601DateFormatter().string(from: Date())
							let id = taskID
							Task { await workspace.edit([id], summary: "Comment on \(id)") { $0.addComment(author: author, text: body, at: stamp) } }
							dismiss()
						}
						.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
					}
				}
		}
		.presentationDetents([.medium, .large])
	}
}

struct TaskEditView: View {
	@Environment(Workspace.self) private var workspace
	@Environment(\.dismiss) private var dismiss
	let task: BacklogTask
	let statuses: [String]
	@State private var title: String
	@State private var status: String
	@State private var priority: String
	@State private var assignees: String
	@State private var labels: String
	@State private var description: String
	@State private var plan: String
	@State private var notes: String
	@State private var finalSummary: String
	@State private var criteria: String
	@State private var definitionOfDone: String

	init(task: BacklogTask, statuses: [String]) {
		self.task = task
		self.statuses = statuses
		_title = State(initialValue: task.title)
		_status = State(initialValue: task.status)
		_priority = State(initialValue: task.priority ?? "")
		_assignees = State(initialValue: task.assignees.joined(separator: ", "))
		_labels = State(initialValue: task.labels.joined(separator: ", "))
		_description = State(initialValue: task.description)
		_plan = State(initialValue: task.plan)
		_notes = State(initialValue: task.notes)
		_finalSummary = State(initialValue: task.finalSummary)
		_criteria = State(initialValue: task.acceptanceCriteria.map(\.text).joined(separator: "\n"))
		_definitionOfDone = State(initialValue: task.definitionOfDone.map(\.text).joined(separator: "\n"))
	}

	var body: some View {
		NavigationStack {
			Form {
				Section("Details") {
					TextField("Title", text: $title).accessibilityIdentifier("edit-title")
					Picker("Status", selection: $status) {
						ForEach(statuses.contains(status) ? statuses : statuses + [status], id: \.self) { Text($0).tag($0) }
					}
					Picker("Priority", selection: $priority) {
						Text("None").tag("")
						ForEach(["high", "medium", "low"], id: \.self) { Text($0.capitalized).tag($0) }
					}
					TextField("Assignees (comma separated)", text: $assignees)
					TextField("Labels (comma separated)", text: $labels)
				}
				editor("Description", $description)
				listEditor("Acceptance criteria (one per line)", $criteria)
				listEditor("Definition of done (one per line)", $definitionOfDone)
				editor("Implementation plan", $plan)
				editor("Implementation notes", $notes)
				editor("Final summary", $finalSummary)
			}
			.formStyle(.grouped)
			.navigationTitle("Edit \(task.id)")
			#if os(iOS)
			.navigationBarTitleDisplayMode(.inline)
			#endif
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
				ToolbarItem(placement: .confirmationAction) {
					Button("Save") { save() }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
						.accessibilityIdentifier("save-task")
				}
			}
		}
		#if os(macOS)
		.frame(minWidth: 520, minHeight: 600)
		#endif
	}

	private func editor(_ title: String, _ text: Binding<String>) -> some View {
		Section(title) {
			TextEditor(text: text).frame(minHeight: 100)
		}
	}

	private func listEditor(_ title: String, _ text: Binding<String>) -> some View {
		Section(title) {
			TextEditor(text: text).frame(minHeight: 70)
		}
	}

	private func split(_ text: String) -> [String] {
		text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
	}

	private func save() {
		let original = task
		let draft = (
			title: title.trimmingCharacters(in: .whitespaces), status: status, priority: priority,
			assignees: split(assignees), labels: split(labels), description: description, plan: plan, notes: notes,
			finalSummary: finalSummary, criteria: criteria.components(separatedBy: .newlines),
			dod: definitionOfDone.components(separatedBy: .newlines)
		)
		Task {
			await workspace.edit([original.id], summary: "Update \(original.id)") { task in
				if draft.title != original.title { task.setTitle(draft.title) }
				if draft.status != original.status { task.setStatus(draft.status) }
				if draft.priority != (original.priority ?? "") { task.setPriority(draft.priority.isEmpty ? nil : draft.priority) }
				if draft.assignees != original.assignees { task.setAssignees(draft.assignees) }
				if draft.labels != original.labels { task.setLabels(draft.labels) }
				if draft.description != original.description { task.setDescription(draft.description) }
				if draft.plan != original.plan { task.setPlan(draft.plan) }
				if draft.notes != original.notes { task.setNotes(draft.notes) }
				if draft.finalSummary != original.finalSummary { task.setFinalSummary(draft.finalSummary) }
				if draft.criteria.map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }) != original.acceptanceCriteria.map(\.text) {
					task.replaceChecklist(.acceptanceCriteria, withLines: draft.criteria)
				}
				if draft.dod.map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }) != original.definitionOfDone.map(\.text) {
					task.replaceChecklist(.definitionOfDone, withLines: draft.dod)
				}
			}
		}
		dismiss()
	}
}
