import Testing
@testable import FrontLog

@Suite("Root view")
struct RootViewTests {
	@Test("shows a summary")
	func summary() {
		#expect(!RootView.summary.isEmpty)
	}
}
