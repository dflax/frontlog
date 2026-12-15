import FrontLogCore
import SwiftUI

/// Three columns on wide screens (repos, tasks, detail) that collapse to a stack on narrow ones,
/// so it behaves the same on iPhone, iPad, Mac and both iPhone Duo postures.
struct RootView: View {
	@Environment(Workspace.self) private var workspace
	@State private var selectedRepo: RepoRef?
	@State private var selectedTask: String?
	@State private var showingAddAccount = false
	@State private var showingSettings = false
	@State private var columns = NavigationSplitViewVisibility.all
	@State private var windowWidth = 1200.0

	var body: some View {
		NavigationSplitView(columnVisibility: $columns) {
			SidebarView(selectedRepo: $selectedRepo, showingAddAccount: $showingAddAccount, showingSettings: $showingSettings)
		} content: {
			ProjectView(selectedTask: $selectedTask)
		} detail: {
			TaskDetailView(taskID: selectedTask, selectedTask: $selectedTask)
		}
		.onGeometryChange(for: Double.self) { $0.size.width } action: { windowWidth = $0 }
		.task { await workspace.loadAllRepositories() }
		.onChange(of: selectedRepo) { _, repo in
			selectedTask = nil
			// In a narrow window the sidebar is an overlay that would keep covering the tasks, so close it.
			if windowWidth < 1200 { columns = .doubleColumn }
			guard let repo else { return }
			Task { await workspace.open(repo) }
		}
		.sheet(isPresented: $showingAddAccount) {
			AddAccountView()
		}
		#if os(iOS)
		.sheet(isPresented: $showingSettings) {
			NavigationStack { SettingsView().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingSettings = false } } } }
		}
		#endif
	}
}

struct SidebarView: View {
	@Environment(Workspace.self) private var workspace
	@Binding var selectedRepo: RepoRef?
	@Binding var showingAddAccount: Bool
	@Binding var showingSettings: Bool
	#if os(macOS)
	@Environment(\.openSettings) private var openSettings
	#endif

	var body: some View {
		List(selection: $selectedRepo) {
			if workspace.accounts.accounts.isEmpty {
				ContentUnavailableView {
					Label("No accounts", systemImage: "person.crop.circle.badge.plus")
				} description: {
					Text("Sign in to GitHub or GitLab to see your Backlog.md projects.")
				} actions: {
					Button("Sign in") { showingAddAccount = true }.buttonStyle(.borderedProminent)
						.accessibilityIdentifier("sign-in-button")
				}
			}
			ForEach(workspace.accounts.accounts) { account in
				Section(sectionTitle(account)) {
					switch workspace.repositories[account.id] ?? .idle {
					case .idle, .loading:
						ProgressView().frame(maxWidth: .infinity)
					case .failed(let message):
						Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
						Button("Try again") { Task { await workspace.loadRepositories(for: account) } }
					case .loaded(let repos):
						if repos.isEmpty { EmptyRepoHint(account: account) }
						ForEach(repos) { repo in
							let ref = RepoRef(account: account, repository: repo)
							Label(repo.fullName, systemImage: repo.isPrivate ? "lock" : "book.closed").tag(ref)
						}
					}
				}
			}
		}
		.navigationTitle("Repositories")
		.accessibilityIdentifier("repositories")
		.refreshable { await workspace.loadAllRepositories() }
		.toolbar {
			ToolbarItem {
				Menu {
					Button("Add account", systemImage: "plus") { showingAddAccount = true }
					Button("Settings", systemImage: "gear") {
						#if os(macOS)
						openSettings()
						#else
						showingSettings = true
						#endif
					}
				} label: {
					Label("Account", systemImage: "person.crop.circle")
				}
				.accessibilityIdentifier("account-menu")
			}
		}
	}

	private func sectionTitle(_ account: Account) -> String {
		"\(account.login) · \(account.provider == .github ? "GitHub" : "GitLab")"
			+ (account.host.host.map { $0 == "github.com" || $0 == "gitlab.com" ? "" : " (\($0))" } ?? "")
	}
}

/// Shown when an account has no repos. For GitHub that usually means the app is not installed yet.
private struct EmptyRepoHint: View {
	let account: Account
	@Environment(\.openURL) private var openURL

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			if account.provider == .github {
				Text("No repositories yet. Front Log can only see repos where you have installed its GitHub App.")
				Button("Choose repositories on GitHub") {
					if let url = URL(string: "https://github.com/settings/installations") { openURL(url) }
				}
			} else {
				Text("No projects found for this account.")
			}
		}
		.font(.callout).foregroundStyle(.secondary)
	}
}
