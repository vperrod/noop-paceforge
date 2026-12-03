import XCTest

/// Diagnostic only, never merged: where the strap detail sits after its data has loaded, per candidate fix.
final class DetailDriftDiagUITests: XCTestCase {
    private func run(_ variant: String, _ flags: [String]) throws {
        let app = XCUIApplication()
        app.launchArguments += ["--demo-seed", "-MyDayFixture", "full", "-PaceForgeFixture"] + flags
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "PaceForgeFixture", withExtension: "json"))
        app.launchEnvironment["PF_FIXTURE_JSON"] = try Fixtures529.merged(Data(contentsOf: url))
        app.launch()
        app.openChip("Health", "day")
        XCTAssertTrue(app.element("myday-strip").waitForExistence(timeout: 30))
        let row = app.element("myday-row-workout-garmin")
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        let header = app.element("workout-detail-header")
        XCTAssertTrue(header.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 5)
        print("DIAG \(variant) headerY=\(header.frame.minY) doneMaxY=\(app.buttons["Done"].firstMatch.frame.maxY)")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "diag \(variant)"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testBase() throws { try run("base", []) }
    func testInlineTitle() throws { try run("inline", ["-DiagInline"]) }
    func testEagerColumn() throws { try run("eager", ["-DiagEager"]) }
    func testAnchorTop() throws { try run("anchortop", ["-DiagAnchorTop"]) }
    func testInlineAndEager() throws { try run("inline-eager", ["-DiagInline", "-DiagEager"]) }
}
