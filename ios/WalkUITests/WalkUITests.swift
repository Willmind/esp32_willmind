import CoreLocation
import XCTest

final class WalkUITests: XCTestCase {
    @MainActor
    func testRecordAndReturnViaSystemLocation() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Location playback is restricted to the simulator.")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        let device = XCUIDevice.shared
        let previous = device.location
        defer { device.location = previous }

        func move(east: Double, north: Double) {
            let coordinate = CLLocationCoordinate2D(latitude: 37 + north / 111_200,
                                                    longitude: -122 + east / 88_800)
            let fix = CLLocation(coordinate: coordinate, altitude: 5,
                                 horizontalAccuracy: 3, verticalAccuracy: 3, timestamp: Date())
            device.location = XCUILocation(location: fix)
        }

        func waitFor(_ text: String) {
            let contains = NSPredicate(format: "label CONTAINS %@", text)
            XCTAssertTrue(app.descendants(matching: .any).matching(contains).firstMatch.waitForExistence(timeout: 12),
                          "未显示：\(text)")
        }

        move(east: 0, north: 0)
        app.launch()
        app.buttons["记录去程"].tap()
        waitFor("已收到定位")
        for (east, north) in [(0, 15), (0, 30), (0, 45), (15, 45), (30, 45)] {
            move(east: Double(east), north: Double(north))
            Thread.sleep(forTimeInterval: 1.5)
        }
        waitFor("已记录去程")
        app.buttons["原路返回"].tap()
        waitFor("向左转")
        device.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        for (east, north) in [(15, 45), (0, 45), (0, 30), (0, 15), (0, 3)] {
            move(east: Double(east), north: Double(north))
            Thread.sleep(forTimeInterval: 1.5)
        }
        // Expire any queued approach fixes before returning to the UI.
        move(east: 300, north: 300)
        Thread.sleep(forTimeInterval: 11)
        app.activate()
        waitFor("已回到起点")
        #endif
    }
}
