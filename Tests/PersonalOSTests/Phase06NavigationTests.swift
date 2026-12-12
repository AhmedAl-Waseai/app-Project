import XCTest
@testable import PersonalOS

/// Phase 06 architecture tests (updated for Phase 5A 11-module promotion).
///
/// The module enum is the source of navigation order and stable identifiers;
/// these tests keep accidental reordering/renaming and missing metadata visible.
@MainActor
final class Phase06NavigationTests: XCTestCase {
    func testModuleCatalogOrderAndRawValuesAreStable() {
        XCTAssertEqual(
            AppSection.allCases.map(\.rawValue),
            [
                "dashboard",
                "planner",
                "tasks",
                "habits",
                "goals",
                "analytics",
                "sleep",
                "finance",
                "library",
                "wellbeing",
                "collections"
            ]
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

        for section in AppSection.allCases {
            router.select(section)
            XCTAssertEqual(router.section, section)
        }
    }
}
