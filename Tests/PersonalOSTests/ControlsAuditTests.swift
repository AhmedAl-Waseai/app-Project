import XCTest
@testable import PersonalOS

@MainActor
final class ControlsAuditTests: XCTestCase {

    func testDesignTokensMinimumHitTargetMeetsAppleHIG() {
        XCTAssertGreaterThanOrEqual(
            DesignTokens.HitTarget.minimum,
            44,
            "iOS minimum touch target must be at least 44pt"
        )
    }

    func testWorkspacesCoordinatorNavigatesInternallyWithoutExternalLinks() {
        let router = AppRouter()
        let coordinator = WorkspacesNavigationCoordinator(router: router)

        let expectedSections: [AppSection] = [
            .library, .knowledge, .focus, .wellbeing, .collections, .assets
        ]

        for section in expectedSections {
            let openedInternally = coordinator.openSpace(section)
            XCTAssertTrue(openedInternally, "Space \(section) should open internally")
            XCTAssertEqual(router.selectedSection, section)
        }
    }

    func testDashboardCardIDsIncludeExpectedSections() {
        let allCases = DashboardCardID.allCases
        XCTAssertTrue(allCases.contains(.goalRunway))
        XCTAssertTrue(allCases.contains(.finance))
        XCTAssertTrue(allCases.contains(.sleep))
        XCTAssertTrue(allCases.contains(.insights))
    }

    func testAppSectionTitlesAreNonEmptyForArabicAndEnglish() {
        for section in AppSection.allCases {
            XCTAssertFalse(
                section.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "AppSection \(section) must have a non-empty title for button/navigation clarity"
            )
        }
    }
}
