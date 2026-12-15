import FrontLogCore
import SwiftUI

struct SettingsView: View {
	@Environment(Workspace.self) private var workspace
	@State private var marker = ""
	@State private var name = ""
	@State private var loaded = false

	var body: some View {
		Form {
			Section {
				TextField("Human-needed label", text: $marker, prompt: Text("human"))
					.accessibilityIdentifier("marker-field")
				TextField("My name", text: $name, prompt: Text(workspace.selection?.account.login ?? "your login"))
			} header: {
				Text("Needs me")
			} footer: {
				Text("Tasks carrying one of these labels (comma separated) or assigned to you appear under Needs me. For example: human, by me.")
			}
			Section("Accounts") {
				ForEach(workspace.accounts.accounts) { account in
					HStack {
						Text("\(account.login) on \(account.host.host ?? "")")
						Spacer()
						Button("Sign out", role: .destructive) { try? workspace.signOut(account) }
					}
				}
				if workspace.accounts.accounts.isEmpty { Text("Not signed in").foregroundStyle(.secondary) }
			}
			Section("Privacy") {
				Text("Front Log talks only to the Git hosts you sign in to. There is no analytics and no third-party SDK. Tokens live in the Keychain.")
					.font(.callout)
			}
		}
		.formStyle(.grouped)
		.navigationTitle("Settings")
		.onAppear {
			guard !loaded else { return }
			marker = workspace.humanMarkerText
			name = workspace.myName ?? ""
			loaded = true
		}
		.onChange(of: marker) { _, value in if loaded { workspace.humanMarkerText = value } }
		.onChange(of: name) { _, value in if loaded { workspace.setMyName(value) } }
		#if os(macOS)
		.frame(width: 460, height: 420)
		#endif
	}
}
