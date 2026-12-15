import AuthenticationServices
import FrontLogCore
import SwiftUI

struct AddAccountView: View {
	@Environment(Workspace.self) private var workspace
	@Environment(SignInCoordinator.self) private var signIn
	@Environment(\.dismiss) private var dismiss
	@Environment(\.openURL) private var openURL
	@Environment(\.webAuthenticationSession) private var webAuthenticationSession
	@State private var showingToken = false
	@State private var githubTask: Task<Void, Never>?

	var body: some View {
		NavigationStack {
			Form {
				switch signIn.state {
				case .showingCode(let code):
					Section("Enter this code on GitHub") {
						Text(code.userCode).font(.system(.largeTitle, design: .monospaced).bold()).textSelection(.enabled)
							.accessibilityIdentifier("device-code")
						Button("Open GitHub") { openURL(code.verificationURI) }
						Text("Waiting for you to approve in the browser…").foregroundStyle(.secondary)
					}
				case .working:
					Section { ProgressView("Signing in…") }
				case .idle, .failed:
					if case .failed(let message) = signIn.state {
						Section { Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
					}
					Section {
						Button("Sign in with GitHub", systemImage: "arrow.right.circle") { startGitHub() }
							.accessibilityIdentifier("github-sign-in")
						Button("Sign in with GitLab", systemImage: "arrow.right.circle") { startGitLab() }
							.accessibilityIdentifier("gitlab-sign-in")
					} footer: {
						Text("GitHub: you will see a short code to enter at github.com/login/device, then choose which repositories Front Log can use. GitLab opens a secure browser sheet.")
					}
					Section {
						DisclosureGroup("Use an access token (self-hosted or other)", isExpanded: $showingToken) {
							TokenForm(onDone: finished)
						}
					}
				}
			}
			.formStyle(.grouped)
			.navigationTitle("Add account")
			#if os(iOS)
			.navigationBarTitleDisplayMode(.inline)
			#endif
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Cancel") {
						githubTask?.cancel()
						signIn.reset()
						dismiss()
					}
				}
			}
		}
		.onDisappear { githubTask?.cancel() }
		#if os(macOS)
		.frame(minWidth: 460, minHeight: 420)
		#endif
	}

	private func finished(_ account: Account?) {
		guard let account else { return }
		Task { await workspace.loadRepositories(for: account) }
		dismiss()
	}

	private func startGitHub() {
		githubTask = Task { finished(await signIn.signInWithGitHub()) }
	}

	private func startGitLab() {
		let request = signIn.beginGitLab()
		Task {
			do {
				let callback = try await webAuthenticationSession.authenticate(using: request.url, callbackURLScheme: "frontlog")
				finished(await signIn.finishGitLab(request, callback: callback))
			} catch {
				signIn.cancelGitLab()
			}
		}
	}
}

private struct TokenForm: View {
	@Environment(SignInCoordinator.self) private var signIn
	let onDone: (Account?) -> Void
	@State private var provider = ProviderKind.github
	@State private var host = "https://github.com"
	@State private var token = ""

	var body: some View {
		Picker("Host type", selection: $provider) {
			Text("GitHub").tag(ProviderKind.github)
			Text("GitLab").tag(ProviderKind.gitlab)
		}
		.onChange(of: provider) { _, value in host = value == .github ? "https://github.com" : "https://gitlab.com" }
		TextField("Server address", text: $host)
			#if os(iOS)
			.textInputAutocapitalization(.never)
			.keyboardType(.URL)
			#endif
			.autocorrectionDisabled()
		SecureField("Personal access token", text: $token)
		Button("Sign in with token") {
			guard let url = URL(string: host.trimmingCharacters(in: .whitespaces)), url.scheme?.hasPrefix("http") == true else { return }
			Task { onDone(await signIn.signIn(provider: provider, host: url, token: token)) }
		}
		.disabled(token.isEmpty || host.isEmpty)
	}
}
