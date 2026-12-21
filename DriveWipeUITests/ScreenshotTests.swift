import XCTest

/// Launches the app in demo mode (fake drives, simulated erase) and saves a
/// screenshot of the window for each step, in light and dark appearance.
/// scripts/screenshots.sh exports them as <scene>-<appearance>.png.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testChooseDrive() { captureBothAppearances(scene: "choose", waitFor: "Use This Drive") }
    func testOptions() { captureBothAppearances(scene: "options", waitFor: "Change Drive") }
    func testErasing() { captureBothAppearances(scene: "erasing", waitFor: "Show Log") }
    func testDone() { captureBothAppearances(scene: "done", waitFor: "Erase Complete") }

    private func captureBothAppearances(scene: String, waitFor label: String) {
        for appearance in ["light", "dark"] {
            capture(scene: scene, appearance: appearance, waitFor: label)
        }
    }

    private func capture(scene: String, appearance: String, waitFor label: String) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-DemoScene", scene,
            "-DemoAppearance", appearance,
            "-ApplePersistenceIgnoreState", "YES",
        ]
        app.launch()
        defer { app.terminate() }

        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 15), "The window didn't appear")
        let marker = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR value == %@", label, label))
            .firstMatch
        XCTAssertTrue(marker.waitForExistence(timeout: 15), "“\(label)” didn't appear in scene \(scene)")
        // Let animations settle before capturing.
        Thread.sleep(forTimeInterval: 1)

        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = "\(scene)-\(appearance)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
