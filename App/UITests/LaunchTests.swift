import XCTest

final class LaunchTests: XCTestCase {
	@MainActor
	func testLaunchShowsRepositoryList() {
		let app = XCUIApplication()
		app.launch()
		XCTAssertTrue(app.staticTexts["Repositories"].waitForExistence(timeout: 10))
	}
}
