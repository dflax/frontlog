import FrontLogCore
import SwiftUI

/// The first screen. It will become the repository list once sign-in exists (TASK-3, TASK-4).
struct RootView: View {
	var body: some View {
		NavigationSplitView {
			List {
				Text("Repositories")
			}
			.navigationTitle("Front Log")
		} detail: {
			ContentUnavailableView(
				"No repository selected",
				systemImage: "tray",
				description: Text(RootView.summary)
			)
		}
	}

	/// Supported Backlog.md baseline, shown until real content exists.
	static let summary = "Backlog.md tasks from your Git repos."
}

#Preview {
	RootView()
}
