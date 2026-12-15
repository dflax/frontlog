import FrontLogCore
import SwiftUI

@main
struct FrontLogApp: App {
	@State private var environment = AppEnvironment()

	var body: some Scene {
		WindowGroup {
			RootView()
				.environment(environment.workspace)
				.environment(environment.signIn)
		}
		#if os(macOS)
		Settings {
			SettingsView()
				.environment(environment.workspace)
		}
		#endif
	}
}
