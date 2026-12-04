import XCTest
@testable import PersonalOS

/// Phase 02 smoke test. The full deterministic suite is added after the test
/// target is confirmed to build and run on macOS and iOS Simulator.
final class PersonalOSTests: XCTestCase {
    func testModuleLoads() {
        XCTAssertTrue(true)
    }
}
