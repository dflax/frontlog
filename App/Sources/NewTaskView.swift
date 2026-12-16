import FrontLogCore
import SwiftUI

/// Capture sheet for a new task or draft. The ID is chosen when the commit is made, not here.
struct NewTaskView: View {
	@Environment(Workspace.self) private var workspace
	@Environment(\.dismiss) private var dismiss
	var onCreated: (String) -> Void

	@State private var title = ""
	@State private var description = ""
	@State private var priority = ""
	@State private var labels = ""
	@State private var criteria = ""
	@State private var asDraft = false
	@State private var isSaving = false
	@State private var errorMessage: String?

	var body: some View {
		NavigationStack {
			Form {
				Section {
					TextField("Title", text: $title).accessibilityIdentifier("new-title")
					Picker("Priority", selection: $priority) {
						Text("None").tag("")
						ForEach(["high", "medium", "low"], id: \.self) { Text($0.capitalized).tag($0) }
					}
					TextField("Labels (comma separated)", text: $labels)
					Toggle("Save as draft", isOn: $asDraft).accessibilityIdentifier("new-as-draft")
				}
				Section("Description") { TextEditor(text: $description).frame(minHeight: 100) }
				Section("Acceptance criteria (one per line)") { TextEditor(text: $criteria).frame(minHeight: 70) }
				if let errorMessage {
					Section { Text(errorMessage).foregroundStyle(.red) }
				}
			}
			.formStyle(.grouped)
			.navigationTitle(asDraft ? "New draft" : "New task")
			#if os(iOS)
			.navigationBarTitleDisplayMode(.inline)
			#endif
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
				ToolbarItem(placement: .confirmationAction) {
					Button("Create") { create() }
						.disabled(isSaving || title.trimmingCharacters(in: .whitespaces).isEmpty)
						.accessibilityIdentifier("create-task")
				}
			}
		}
		#if os(macOS)
		.frame(minWidth: 480, minHeight: 520)
		#endif
	}

	private func create() {
		let input = NewTaskInput(
			title: title, description: description, priority: priority.isEmpty ? nil : priority,
			labels: labels.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
			assignees: [], acceptanceCriteria: criteria.components(separatedBy: .newlines)
		)
		isSaving = true
		errorMessage = nil
		Task {
			do {
				let id = try await workspace.create(input, asDraft: asDraft)
				onCreated(id)
				dismiss()
			} catch {
				errorMessage = Workspace.message(error)
				isSaving = false
			}
		}
	}
}
