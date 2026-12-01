import XCTest

/// Plan > Week > Plan a workout: the minutes field opens empty, so no length is sent unless one is typed. Fixture-backed.
final class AddWorkoutMinutesUITests: XCTestCase {
    func testTheAddFormOpensWithEmptyMinutes() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--demo-seed", "-theme.appearance", "dark", "-PaceForgeFixture", "-Plan529Open", "week:2026-W47"])
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"),
                                "The synthetic fixture should be bundled with the UI tests.")
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        dumpHierarchyOnFailure(app)
        app.openTab("Plan")
        let add = app.element("plan529-add")
        XCTAssertTrue(add.waitForExistence(timeout: 30), "The week should have one plus button.")
        add.tap()
        XCTAssertTrue(app.element("plan529-add-plan").waitForExistence(timeout: 15), "It should offer Plan a workout.")
        app.element("plan529-add-plan").tap()
        let minutes = app.textFields["plan529-add-minutes"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 15), "The form should have a minutes field.")
        XCTAssertEqual(minutes.placeholderValue, "from the text")
        // An empty text field reports its placeholder as its value.
        XCTAssertEqual(minutes.value as? String, "from the text")
    }
}
