import XCTest

final class LaunchTests: XCTestCase {
	@MainActor
	private func launch() -> XCUIApplication {
		let app = XCUIApplication()
		app.launchArguments = ["-UITestHost"]
		app.launch()
		// On iPad in portrait the repository list starts hidden behind the sidebar button.
		if !exists("tester/demo", in: app, timeout: 4) { tap("Show Sidebar", in: app) }
		return app
	}

	/// Taps the first element with this label, whatever its type, since lists differ between iOS and macOS.
	@MainActor
	private func tap(_ label: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
		let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR title CONTAINS %@", label, label, label)).firstMatch
		XCTAssertTrue(element.waitForExistence(timeout: 10), "Could not find \(label)", file: file, line: line)
		#if os(macOS)
		element.click()
		#else
		element.tap()
		#endif
	}

	@MainActor
	private func exists(_ label: String, in app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
		app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR title CONTAINS %@", label, label, label)).firstMatch.waitForExistence(timeout: timeout)
	}

	@MainActor
	func testLaunchShowsSignedInRepositories() {
		let app = launch()
		XCTAssertTrue(exists("tester/demo", in: app))
		XCTAssertTrue(exists("tester/empty", in: app))
	}

	@MainActor
	func testOpeningARepoShowsTasksByStatusAndTheirDetail() {
		let app = launch()
		tap("tester/demo", in: app)
		XCTAssertTrue(exists("Write the docs", in: app))
		XCTAssertTrue(exists("Build the thing", in: app))
		tap("Write the docs", in: app)
		XCTAssertTrue(app.staticTexts["task-title"].waitForExistence(timeout: 10) || exists("Docs are readable", in: app))
		XCTAssertTrue(exists("Docs are readable", in: app))
	}

	@MainActor
	func testABranchCanBeChosen() {
		let app = launch()
		tap("tester/demo", in: app)
		XCTAssertTrue(exists("Write the docs", in: app))
		XCTAssertFalse(exists("Only on the feature branch", in: app, timeout: 1))
		let menu = app.descendants(matching: .any)["branch-menu"].firstMatch
		XCTAssertTrue(menu.waitForExistence(timeout: 10))
		#if os(macOS)
		menu.click()
		#else
		menu.tap()
		#endif
		tap("feature", in: app)
		XCTAssertTrue(exists("Only on the feature branch", in: app))
	}

	@MainActor
	func testARepoWithoutABacklogExplainsWhy() {
		let app = launch()
		tap("tester/empty", in: app)
		XCTAssertTrue(exists("No Backlog.md project", in: app))
	}

	@MainActor
	func testNeedsMeListsTasksCarryingTheHumanLabel() {
		let app = launch()
		tap("tester/demo", in: app)
		tap("Needs me", in: app)
		XCTAssertTrue(exists("Write the docs", in: app))
		XCTAssertFalse(exists("Ship it", in: app, timeout: 1))
	}

	@MainActor
	func testBlockedListsTasksWaitingOnUnfinishedWork() {
		let app = launch()
		tap("tester/demo", in: app)
		tap("Blocked", in: app)
		XCTAssertTrue(exists("Waiting on TASK-1", in: app))
	}

	@MainActor
	private func click(id: String, in app: XCUIApplication) {
		let element = app.descendants(matching: .any)[id].firstMatch
		XCTAssertTrue(element.waitForExistence(timeout: 10), "Could not find \(id)")
		#if os(macOS)
		element.click()
		#else
		element.tap()
		#endif
	}

	@MainActor
	func testChangingAStatusFromTheDetailPushesAndShowsTheNewStatus() {
		let app = launch()
		tap("tester/demo", in: app)
		tap("Build the thing", in: app)
		click(id: "status-menu", in: app)
		tap("Done", in: app)
		let menu = app.descendants(matching: .any)["status-menu"].firstMatch
		let predicate = NSPredicate(format: "label CONTAINS 'Done' OR title CONTAINS 'Done' OR value CONTAINS 'Done'")
		expectation(for: predicate, evaluatedWith: menu)
		waitForExpectations(timeout: 10)
		XCTAssertFalse(app.descendants(matching: .any)["pending-edit"].firstMatch.exists)
	}

	@MainActor
	func testCleanUpArchivesFinishedTasksAfterConfirmation() {
		let app = launch()
		tap("tester/demo", in: app)
		XCTAssertTrue(exists("Ship it", in: app))
		click(id: "board-actions", in: app)
		tap("Clean up", in: app)
		tap("Archive in one commit", in: app)
		let gone = NSPredicate(format: "exists == false")
		let ship = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Ship it' OR value CONTAINS 'Ship it'")).firstMatch
		expectation(for: gone, evaluatedWith: ship)
		waitForExpectations(timeout: 10)
	}

	@MainActor
	func testANewTaskIsCreatedAndShownOnTheBoard() {
		let app = launch()
		tap("tester/demo", in: app)
		click(id: "new-task", in: app)
		let title = app.descendants(matching: .any)["new-title"].firstMatch
		XCTAssertTrue(title.waitForExistence(timeout: 10))
		#if os(macOS)
		title.click()
		#else
		title.tap()
		#endif
		title.typeText("Captured on the phone")
		click(id: "create-task", in: app)
		XCTAssertTrue(exists("Captured on the phone", in: app))
		XCTAssertTrue(exists("TASK-5", in: app))
	}

	@MainActor
	func testADraftCanBePromotedToATask() {
		let app = launch()
		tap("tester/demo", in: app)
		// Drafts sit at the bottom of the board, below the fold in a small window.
		let board = app.descendants(matching: .any)["board"].firstMatch
		XCTAssertTrue(board.waitForExistence(timeout: 10))
		#if os(macOS)
		board.scroll(byDeltaX: 0, deltaY: -600)
		#else
		board.swipeUp()
		#endif
		tap("Maybe later", in: app)
		click(id: "promote-draft", in: app)
		XCTAssertTrue(exists("TASK-5", in: app))
		XCTAssertFalse(app.descendants(matching: .any)["promote-draft"].firstMatch.waitForExistence(timeout: 3))
	}
}
