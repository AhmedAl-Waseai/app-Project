import XCTest
@testable import PersonalOS

@MainActor
final class Phase5FAccessibilityRTLTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suiteName = "Phase5F.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    func testLocalizedTitlesProvideArabicAndEnglishVariants() {
        for period in DashboardTimelinePeriod.allCases {
            XCTAssertFalse(period.title(isEnglish: false).isEmpty)
            XCTAssertFalse(period.title(isEnglish: true).isEmpty)
            XCTAssertNotEqual(period.title(isEnglish: false), period.title(isEnglish: true))
        }

        for state in ActivityExecutionState.allCases {
            XCTAssertFalse(state.title(isEnglish: false).isEmpty)
            XCTAssertFalse(state.title(isEnglish: true).isEmpty)
        }

        for reason in ExecutionPresetReason.allCases {
            XCTAssertFalse(reason.title(isEnglish: false).isEmpty)
            XCTAssertFalse(reason.title(isEnglish: true).isEmpty)
        }
    }

    func testTimelinePeriodCollapsePersistenceIsIndependent() {
        let defaults = makeDefaults("TimelineCollapse")
        let current: DashboardTimelinePeriod = .morning

        XCTAssertFalse(DashboardTimelinePeriodStore.isCollapsed(.morning, currentPeriod: current, defaults: defaults))
        XCTAssertTrue(DashboardTimelinePeriodStore.isCollapsed(.evening, currentPeriod: current, defaults: defaults))

        DashboardTimelinePeriodStore.setCollapsed(.morning, collapsed: true, currentPeriod: current, defaults: defaults)
        DashboardTimelinePeriodStore.setCollapsed(.evening, collapsed: false, currentPeriod: current, defaults: defaults)

        XCTAssertTrue(DashboardTimelinePeriodStore.isCollapsed(.morning, currentPeriod: current, defaults: defaults))
        XCTAssertFalse(DashboardTimelinePeriodStore.isCollapsed(.evening, currentPeriod: current, defaults: defaults))
    }

    func testWeekStartOverrideHonorsUserChoice() {
        let defaults = makeDefaults("WeekStartRTL")
        defaults.set(7, forKey: AppSettingsKeys.weekStartWeekdayOverride) // السبت
        XCTAssertEqual(DailyPlannerEngine.effectiveFirstWeekday(defaults: defaults), 7)

        defaults.set(1, forKey: AppSettingsKeys.weekStartWeekdayOverride) // الأحد
        XCTAssertEqual(DailyPlannerEngine.effectiveFirstWeekday(defaults: defaults), 1)
    }

    func testIntentionDuplicateConversionGuardPreventsDoubleEntities() throws {
        let defaults = makeDefaults("IntentionDupGuard")
        let item = try XCTUnwrap(IntentionsInboxStore.add(title: "قراءة كتاب جديد", category: .reading, defaults: defaults))
        let firstID = UUID()
        let secondID = UUID()

        let converted = IntentionsInboxStore.markConverted(id: item.id, entityID: firstID, kind: .reading, defaults: defaults)
        XCTAssertTrue(converted)

        // محاولة تحويل ثانية يجب ألا تغير المرجع الأصلي
        let retry = IntentionsInboxStore.markConverted(id: item.id, entityID: secondID, kind: .task, defaults: defaults)
        XCTAssertFalse(retry)

        let stored = IntentionsInboxStore.loadAll(defaults: defaults).first(where: { $0.id == item.id })
        XCTAssertEqual(stored?.convertedEntityID, firstID)
        XCTAssertEqual(stored?.convertedEntityKind, .reading)
    }
}
