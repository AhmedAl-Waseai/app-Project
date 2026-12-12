import XCTest
import SwiftUI
@testable import PersonalOS

@MainActor
final class Phase5ANavigationAndTokensTests: XCTestCase {

    // MARK: - AppSection & Route Uniqueness

    func testNoDuplicateSectionRawValuesOrTabHosts() {
        let rawValues = AppSection.allCases.map(\.rawValue)
        XCTAssertEqual(Set(rawValues).count, rawValues.count, "AppSection rawValues must be unique")

        // Every section maps cleanly to one of the 4 fixed iPhone tab hosts (no More tab)
        XCTAssertEqual(IOSTabHost.allCases.count, 4)
        for section in AppSection.allCases {
            XCTAssertTrue(IOSTabHost.allCases.contains(section.iosTabHost))
        }
    }

    func testFivePromotedCentersAreFirstClassSections() {
        let promoted: [AppSection] = [.planner, .analytics, .library, .wellbeing, .collections]
        for section in promoted {
            XCTAssertTrue(AppSection.allCases.contains(section))
            XCTAssertFalse(section.title.isEmpty)
            XCTAssertFalse(section.systemImage.isEmpty)
            XCTAssertFalse(section.subtitle.isEmpty)
        }
    }

    func testMacOSSidebarGroupsCoverAllSectionsWithoutOverlap() {
        let grouped = AppSectionGroup.allCases.flatMap(\.sections)
        XCTAssertEqual(Set(grouped).count, AppSection.allCases.count)
        XCTAssertEqual(AppSectionGroup.core.sections, [.dashboard, .planner, .tasks, .habits])
        XCTAssertEqual(AppSectionGroup.direction.sections, [.goals, .analytics])
        XCTAssertEqual(AppSectionGroup.workspaces.sections, [.sleep, .finance, .library, .wellbeing, .collections])
    }

    // MARK: - Pinned Workspaces & Navigation State

    func testPinnedWorkspacesDefaultAndToggle() {
        let theme = AppTheme(persists: false)
        XCTAssertEqual(theme.pinnedWorkspaces, [.goals, .analytics])
        XCTAssertTrue(theme.isWorkspacePinned(.goals))

        theme.togglePinnedWorkspace(.sleep)
        XCTAssertTrue(theme.isWorkspacePinned(.sleep))

        theme.togglePinnedWorkspace(.sleep)
        XCTAssertFalse(theme.isWorkspacePinned(.sleep))

        // Core tabs are not workspace destinations and should not be pinned inside Workspaces
        theme.togglePinnedWorkspace(.tasks)
        XCTAssertFalse(theme.isWorkspacePinned(.tasks))
    }

    func testShellPlanWorkspaceTabs() {
        let shell = AppShell()
        XCTAssertEqual(shell.selectedPlanTab, .timeline)
        shell.selectedPlanTab = .tasks
        XCTAssertEqual(shell.selectedPlanTab, .tasks)
        shell.selectedPlanTab = .calendar
        XCTAssertEqual(shell.selectedPlanTab, .calendar)
    }

    // MARK: - Deep Link Preservation

    func testDeepLinksPreserveAllExistingRoutes() {
        let router = AppRouter()
        let shell = AppShell()
        let habitID = UUID()
        let taskID = UUID()
        let goalID = UUID()

        DeepLinkRouter.apply(
            DeepLinkRouter.url(for: .habit(habitID)),
            router: router,
            shell: shell,
            activeHabitIDs: [habitID],
            taskIDs: [taskID],
            goalIDs: [goalID],
            linkedBookHabitID: { _ in nil }
        )
        XCTAssertEqual(router.section, .habits)
        XCTAssertEqual(shell.pendingTappedHabitID, habitID)

        DeepLinkRouter.apply(
            DeepLinkRouter.url(for: .task(taskID)),
            router: router,
            shell: shell,
            activeHabitIDs: [habitID],
            taskIDs: [taskID],
            goalIDs: [goalID],
            linkedBookHabitID: { _ in nil }
        )
        XCTAssertEqual(router.section, .tasks)
        XCTAssertEqual(shell.pendingTappedTaskID, taskID)

        DeepLinkRouter.apply(
            DeepLinkRouter.url(for: .goal(goalID)),
            router: router,
            shell: shell,
            activeHabitIDs: [habitID],
            taskIDs: [taskID],
            goalIDs: [goalID],
            linkedBookHabitID: { _ in nil }
        )
        XCTAssertEqual(router.section, .goals)
        XCTAssertEqual(shell.pendingTappedGoalID, goalID)
    }

    // MARK: - Quick Capture Routing

    func testQuickCaptureSupportsAllCoreTypesIncludingKnowledge() {
        let rawValues = QuickComposerChoice.allCases.map(\.rawValue)
        XCTAssertEqual(Set(rawValues).count, rawValues.count)
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.habit))
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.task))
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.goal))
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.knowledge))
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.finance))
        XCTAssertTrue(QuickComposerChoice.allCases.contains(.sleep))

        for section in AppSection.allCases {
            let choice = QuickComposerChoice(section: section)
            XCTAssertFalse(choice.title.isEmpty)
            XCTAssertFalse(choice.systemImage.isEmpty)
        }
    }

    // MARK: - Theme Consistency (Classic / Frost / Aurora x Light / Dark)

    func testThemeTokensResolveAcrossAllThemesAndAppearances() {
        for visualTheme in AppVisualTheme.allCases {
            for scheme in [ColorScheme.light, ColorScheme.dark] {
                let normal = ThemeTokens.resolve(for: visualTheme, colorScheme: scheme, reduceTransparency: false)
                let reduced = ThemeTokens.resolve(for: visualTheme, colorScheme: scheme, reduceTransparency: true)
                XCTAssertGreaterThan(normal.cardRadius, 0)
                XCTAssertGreaterThan(normal.heroRadius, 0)
                XCTAssertFalse(reduced.usesMaterialOnCards)
            }
        }
    }

    // MARK: - DesignTokens & RTL / Localization

    func testDesignTokensSanity() {
        XCTAssertLessThan(DesignTokens.IconSize.xs, DesignTokens.IconSize.sm)
        XCTAssertLessThan(DesignTokens.IconSize.sm, DesignTokens.IconSize.md)
        XCTAssertLessThan(DesignTokens.IconSize.md, DesignTokens.IconSize.lg)
        XCTAssertLessThan(DesignTokens.IconSize.lg, DesignTokens.IconSize.hero)
        XCTAssertGreaterThan(DesignTokens.Motion.snappyDuration, 0)
        XCTAssertGreaterThan(DesignTokens.Motion.smoothDuration, 0)
    }

    func testRTLLocalizationSupport() {
        XCTAssertEqual(AppLanguage.arabic.layoutDirection, .rightToLeft)
        XCTAssertEqual(AppLanguage.english.layoutDirection, .leftToRight)

        let defaults = UserDefaults.standard
        let previous = defaults.string(forKey: AppSettingsKeys.language)
        defer {
            if let previous {
                defaults.set(previous, forKey: AppSettingsKeys.language)
            } else {
                defaults.removeObject(forKey: AppSettingsKeys.language)
            }
        }

        defaults.set(AppLanguage.arabic.rawValue, forKey: AppSettingsKeys.language)
        let arabicTitles = AppSection.allCases.map(\.title)
        XCTAssertTrue(arabicTitles.allSatisfy { !$0.isEmpty })

        defaults.set(AppLanguage.english.rawValue, forKey: AppSettingsKeys.language)
        let englishTitles = AppSection.allCases.map(\.title)
        XCTAssertTrue(englishTitles.allSatisfy { !$0.isEmpty })
        XCTAssertNotEqual(arabicTitles, englishTitles)
    }

    // MARK: - UX Duplication Audit & Navigation Refinement

    func testPlanWorkspaceTabDistinctnessAndCalendarRouting() {
        let tabs = PlanWorkspaceTab.allCases
        XCTAssertEqual(tabs, [.timeline, .tasks, .intentions, .calendar])
        XCTAssertEqual(Set(tabs.map(\.rawValue)).count, 4)
        XCTAssertEqual(Set(tabs.map(\.title)).count, 4)

        let shell = AppShell()
        let router = AppRouter()
        shell.selectedPlanTab = .calendar
        router.select(.planner)
        XCTAssertEqual(router.section, .planner)
        XCTAssertEqual(shell.selectedPlanTab, .calendar)

        shell.selectedPlanTab = .timeline
        XCTAssertEqual(shell.selectedPlanTab, .timeline)
    }

    func testDailyPlannerViewEmbeddedVsStandaloneConfiguration() {
        let standalone = DailyPlannerView()
        XCTAssertTrue(standalone.showsModePicker)
        XCTAssertTrue(standalone.showsCloseButton)
        XCTAssertNil(standalone.onOpenTimeline)

        var timelineCallbackInvoked = false
        let embeddedCalendar = DailyPlannerView(
            initialMode: .calendar,
            showsModePicker: false,
            showsCloseButton: false,
            onOpenTimeline: { timelineCallbackInvoked = true }
        )
        XCTAssertFalse(embeddedCalendar.showsModePicker)
        XCTAssertFalse(embeddedCalendar.showsCloseButton)
        embeddedCalendar.onOpenTimeline?()
        XCTAssertTrue(timelineCallbackInvoked)
    }

    func testPriorityPinsReferenceOriginalEntitiesWithoutDuplication() {
        var data = Data()
        let taskID = UUID()
        let habitID = UUID()

        DailyPriorityStore.setTask(taskID, pinned: true, in: &data)
        DailyPriorityStore.setHabit(habitID, pinned: true, in: &data)

        let pins = DailyPriorityStore.decode(data)
        XCTAssertEqual(pins.taskIDs, [taskID])
        XCTAssertEqual(pins.habitIDs, [habitID])

        // Re-pinning the same ID remains idempotent
        DailyPriorityStore.setTask(taskID, pinned: true, in: &data)
        XCTAssertEqual(DailyPriorityStore.decode(data).taskIDs.count, 1)

        DailyPriorityStore.setTask(taskID, pinned: false, in: &data)
        XCTAssertTrue(DailyPriorityStore.decode(data).taskIDs.isEmpty)
        XCTAssertEqual(DailyPriorityStore.decode(data).habitIDs, [habitID])
    }

    func testIntentionsSingleConversionGuardPreventsDuplicates() {
        let suiteName = "IntentionsSingleConversionTest-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Expected isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let item = IntentionsInboxStore.add(
            title: "مراجعة الخطة الفصلية",
            kind: .taskCandidate,
            defaults: defaults
        )
        let targetEntityID = UUID()

        let firstConversion = IntentionsInboxStore.markConverted(
            id: item.id,
            entityID: targetEntityID,
            entityKind: .task,
            defaults: defaults
        )
        XCTAssertTrue(firstConversion)

        let duplicateConversion = IntentionsInboxStore.markConverted(
            id: item.id,
            entityID: UUID(),
            entityKind: .goal,
            defaults: defaults
        )
        XCTAssertFalse(duplicateConversion)

        let stored = IntentionsInboxStore.loadAll(defaults: defaults).first { $0.id == item.id }
        XCTAssertEqual(stored?.convertedEntityID, targetEntityID)
        XCTAssertEqual(stored?.convertedEntityKind, .task)
    }
}
