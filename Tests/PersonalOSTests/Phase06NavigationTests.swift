import XCTest
@testable import PersonalOS

/// Phase 06 architecture tests (updated for top-level Goals promotion).
///
/// The module enum is the source of tab order and stable identifiers; these
/// tests keep accidental reordering/renaming and missing metadata visible.
@MainActor
final class Phase06NavigationTests: XCTestCase {
    func testModuleCatalogOrderAndRawValuesAreStable() {
        XCTAssertEqual(
            AppSection.allCases.map(\.rawValue),
            ["dashboard", "tasks", "habits", "finance", "sleep", "goals"]
        )
    }

    func testEveryModuleHasDisplayMetadata() {
        for section in AppSection.allCases {
            XCTAssertFalse(section.title.isEmpty)
            XCTAssertFalse(section.systemImage.isEmpty)
            XCTAssertFalse(section.subtitle.isEmpty)
        }
    }

    func testRouterStartsOnDashboardAndSelectsModules() {
        let router = AppRouter()
        XCTAssertEqual(router.section, .dashboard)

        router.select(.tasks)
        XCTAssertEqual(router.section, .tasks)

        router.select(.habits)
        XCTAssertEqual(router.section, .habits)

        router.select(.finance)
        XCTAssertEqual(router.section, .finance)

        router.select(.sleep)
        XCTAssertEqual(router.section, .sleep)

        router.select(.goals)
        XCTAssertEqual(router.section, .goals)
    }
}
