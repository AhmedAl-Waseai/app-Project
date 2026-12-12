import XCTest
@testable import PersonalOS

/// D3-A: macOS workspace foundation tests (sidebar, command palette, quick find,
/// and guaranteeing that inspecting data never records achievements).
@MainActor
final class D3AWorkspaceTests: XCTestCase {
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "D3A.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    // MARK: - Sidebar

    func testPinnedSectionsAreUniqueAndFollowCanonicalOrder() {
        let defaults = makeDefaults("PinnedOrder")
        MacSidebarPreferences.savePinnedSections([.analytics, .goals, .goals], defaults: defaults)

        XCTAssertEqual(MacSidebarPreferences.loadPinnedSections(defaults: defaults), [.goals, .analytics])
    }

    func testTogglingPinnedSectionAddsAndRemovesWithoutDuplication() {
        var raw = MacSidebarPreferences.togglingPinned(.goals, raw: "")
        XCTAssertEqual(MacSidebarPreferences.parseSections(raw), [.goals])

        raw = MacSidebarPreferences.togglingPinned(.library, raw: raw)
        XCTAssertEqual(MacSidebarPreferences.parseSections(raw), [.goals, .library])

        raw = MacSidebarPreferences.togglingPinned(.goals, raw: raw)
        XCTAssertEqual(MacSidebarPreferences.parseSections(raw), [.library])
        XCTAssertFalse(MacSidebarPreferences.isPinned(.goals, raw: raw))
    }

    func testPinnedSectionIsNotRepeatedInsideItsGroup() {
        let raw = MacSidebarPreferences.encodeSections([.goals])
        let visible = MacSidebarPreferences.visibleSections(
            in: .direction,
            pinnedRaw: raw,
            collapsedRaw: ""
        )
        XCTAssertEqual(visible, [.analytics])
    }

    func testCollapsedGroupsPersistAndHideTheirSections() {
        let defaults = makeDefaults("Collapsed")
        MacSidebarPreferences.saveCollapsedGroups([.workspaces], defaults: defaults)
        XCTAssertEqual(MacSidebarPreferences.loadCollapsedGroups(defaults: defaults), [.workspaces])

        let visible = MacSidebarPreferences.visibleSections(
            in: .workspaces,
            pinnedRaw: "",
            collapsedRaw: MacSidebarPreferences.encodeGroups([.workspaces])
        )
        XCTAssertTrue(visible.isEmpty)
    }

    func testLastSectionPersistsAcrossLaunches() {
        let defaults = makeDefaults("LastSection")
        MacSidebarPreferences.saveLastSection(.analytics, defaults: defaults)
        XCTAssertEqual(MacSidebarPreferences.loadLastSection(defaults: defaults), .analytics)

        MacSidebarPreferences.saveLastSection(.habits, defaults: defaults)
        XCTAssertEqual(MacSidebarPreferences.loadLastSection(defaults: defaults), .habits)
    }

    func testRouterSelectsEveryModuleWithoutDuplicatingNavigationState() {
        let router = AppRouter()
        XCTAssertEqual(router.section, .dashboard)

        for section in AppSection.allCases {
            router.select(section)
            XCTAssertEqual(router.section, section)
        }
    }

    // MARK: - Command Palette

    func testCommandCatalogCoversEveryModuleWithUniqueIdentifiers() {
        for section in AppSection.allCases {
            let commands = CommandPaletteCatalog.commands(for: section, language: .arabic)
            let ids = commands.map(\.id)
            XCTAssertEqual(ids.count, Set(ids).count, "Command IDs must be unique in \(section.rawValue)")

            for module in AppSection.allCases {
                XCTAssertTrue(
                    commands.contains { $0.action == .navigate(module) },
                    "Missing navigation command for \(module.rawValue) from \(section.rawValue)"
                )
            }

            XCTAssertTrue(commands.contains { $0.action == .focusSearch })
            XCTAssertTrue(commands.contains { $0.action == .toggleInspector })
            XCTAssertTrue(commands.contains { $0.action == .openSettings })
        }
    }

    func testCommandCatalogUsesContextualCreationCommand() {
        let taskCommands = CommandPaletteCatalog.commands(for: .tasks, language: .arabic)
        XCTAssertTrue(taskCommands.contains { $0.action == .create(.task) })

        let habitCommands = CommandPaletteCatalog.commands(for: .habits, language: .arabic)
        XCTAssertTrue(habitCommands.contains { $0.action == .create(.habit) })

        let dashboardCommands = CommandPaletteCatalog.commands(for: .dashboard, language: .arabic)
        XCTAssertTrue(dashboardCommands.contains { $0.action == .quickCapture })
    }

    func testCommandPaletteFilteringAndSelectionWrap() {
        let commands = CommandPaletteCatalog.commands(for: .goals, language: .arabic)
        let filtered = CommandPaletteEngine.filter(commands, query: "الأهداف")
        XCTAssertTrue(filtered.contains { $0.id == "nav.goals" })

        let createFiltered = CommandPaletteEngine.filter(commands, query: "هدف جديد")
        XCTAssertTrue(createFiltered.contains { $0.id == "create.goal" })

        XCTAssertEqual(CommandPaletteEngine.normalizedSelection(-4, count: 3), 0)
        XCTAssertEqual(CommandPaletteEngine.normalizedSelection(99, count: 3), 2)
        XCTAssertEqual(CommandPaletteEngine.movedSelection(2, delta: 1, count: 3), 0)
        XCTAssertEqual(CommandPaletteEngine.movedSelection(0, delta: -1, count: 3), 2)
    }

    func testCommandPaletteExecutorRoutesActionsThroughExistingServices() {
        let router = AppRouter()
        let shell = AppShell()
        let executor = CommandPaletteExecutor(router: router, shell: shell)

        executor.execute(.navigate(.analytics))
        XCTAssertEqual(router.section, .analytics)

        executor.execute(.create(.goal))
        XCTAssertEqual(shell.quickAddTarget, .goal)
        XCTAssertFalse(shell.showsQuickComposer)

        executor.execute(.quickCapture)
        XCTAssertTrue(shell.showsQuickComposer)

        executor.execute(.focusSearch)
        XCTAssertTrue(shell.showsQuickFind)

        executor.execute(.openSettings)
        XCTAssertTrue(shell.showsSettings)
    }

    func testNewItemCommandIsContextAwareAndAvoidsDoubleOverlays() {
        let shell = AppShell()
        shell.showsQuickComposer = true

        shell.handleNewItemCommand(section: .habits)
        XCTAssertEqual(shell.quickAddTarget, .habit)
        XCTAssertFalse(shell.showsQuickComposer)

        shell.handleNewItemCommand(section: .dashboard)
        XCTAssertTrue(shell.showsQuickComposer)

        shell.handleNewItemCommand(section: .library)
        XCTAssertEqual(shell.quickAddTarget, .knowledge)
        XCTAssertFalse(shell.showsQuickComposer)
    }

    // MARK: - Quick Find

    func testQuickFindFiltersAcrossKindsAndFoldsDiacritics() {
        let results = [
            MacQuickFindResult(
                id: "task.1",
                kind: .task,
                title: "مراجعة التقرير",
                subtitle: "مهمة",
                systemImage: "circle",
                section: .tasks,
                targetID: UUID()
            ),
            MacQuickFindResult(
                id: "habit.1",
                kind: .habit,
                title: "مُذاكرة يومية",
                subtitle: "عادة",
                systemImage: "checkmark.circle.fill",
                section: .habits,
                targetID: UUID()
            ),
            MacQuickFindResult(
                id: "goal.1",
                kind: .goal,
                title: "إنهاء المشروع",
                subtitle: "هدف",
                systemImage: "target",
                section: .goals,
                targetID: UUID()
            )
        ]

        XCTAssertEqual(
            MacQuickFindEngine.filter(results, query: "التقرير").map(\.id),
            ["task.1"]
        )
        XCTAssertEqual(
            MacQuickFindEngine.filter(results, query: "مذاكرة").map(\.id),
            ["habit.1"]
        )
        XCTAssertEqual(
            MacQuickFindEngine.filter(results, query: "المشروع").map(\.id),
            ["goal.1"]
        )
        XCTAssertEqual(MacQuickFindEngine.filter(results, query: "لا يوجد").count, 0)
    }

    func testQuickFindSectionsCoverEveryModule() {
        let sections = MacQuickFindEngine.sectionResults(language: .arabic)
        XCTAssertEqual(sections.count, AppSection.allCases.count)
        XCTAssertEqual(Set(sections.map(\.section)), Set(AppSection.allCases))
        XCTAssertTrue(sections.allSatisfy { $0.kind == .section && $0.targetID == nil })
    }

    func testQuickFindHonorsResultLimit() {
        let results = (0..<12).map { index in
            MacQuickFindResult(
                id: "task.\(index)",
                kind: .task,
                title: "مهمة \(index)",
                subtitle: "مهمة",
                systemImage: "circle",
                section: .tasks,
                targetID: UUID()
            )
        }
        XCTAssertEqual(MacQuickFindEngine.filter(results, query: "", limit: 5).count, 5)
        XCTAssertEqual(MacQuickFindEngine.filter(results, query: "مهمة", limit: 100).count, 12)
    }

    // MARK: - Inspector safety

    func testInspectorDataReadsDoNotRecordActivityOrAwardXP() {
        let defaults = makeDefaults("InspectorSafety")
        let now = Calendar.gregorian().date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 9)) ?? .now
        let today = DayKey(date: now, calendar: .gregorian())

        let habit = Habit(name: "قراءة", createdAt: now)
        habit.createdDayKey = DayKey(year: 2026, month: 11, day: 1).rawValue
        let goal = Goal(title: "هدف تجريبي", createdAt: now)

        let xpBefore = ActivityLedgerPersistence.totalLedgerXP(defaults: defaults)
        let eventsBefore = ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count

        _ = GoalRoutinePersistence.extendedData(for: goal.id, defaults: defaults)
        _ = GoalIntelligenceEngine.analyze(
            goal: goal,
            allGoals: [goal],
            tasks: [],
            links: [],
            habits: [habit],
            now: now,
            calendar: .gregorian(),
            defaults: defaults
        )
        _ = HabitSmartEngine.analyze(
            habit: habit,
            allHabits: [habit],
            today: today,
            calendar: .gregorian(),
            defaults: defaults
        )
        _ = HabitRecoveryEngine.analyze(
            habit: habit,
            allHabits: [habit],
            today: today,
            calendar: .gregorian(),
            defaults: defaults
        )
        _ = LibraryPersistence.loadBooks()
        _ = LearningKnowledgeStore.loadCourses()
        _ = LearningKnowledgeStore.loadKnowledge()
        _ = CollectionsStore.loadAll()

        XCTAssertEqual(ActivityLedgerPersistence.totalLedgerXP(defaults: defaults), xpBefore)
        XCTAssertEqual(
            ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).count,
            eventsBefore
        )
        XCTAssertTrue(ActivityLedgerPersistence.publicTimeline(limit: 500, includePrivate: true, defaults: defaults).isEmpty)
    }

    func testSidebarVisibilityPersistsAcrossLaunches() {
        let defaults = makeDefaults("SidebarVisibility")
        XCTAssertTrue(MacSidebarPreferences.loadSidebarVisible(defaults: defaults))

        MacSidebarPreferences.saveSidebarVisible(false, defaults: defaults)
        XCTAssertFalse(MacSidebarPreferences.loadSidebarVisible(defaults: defaults))

        MacSidebarPreferences.saveSidebarVisible(true, defaults: defaults)
        XCTAssertTrue(MacSidebarPreferences.loadSidebarVisible(defaults: defaults))
    }

    func testDismissTransientOverlaysClearsAllTransientSurfaces() {
        let shell = AppShell()
        shell.showsCommandPalette = true
        shell.showsQuickFind = true
        shell.showsQuickComposer = true
        shell.quickAddTarget = .task
        shell.showsSettings = true

        XCTAssertTrue(shell.dismissTransientOverlays())
        XCTAssertFalse(shell.showsCommandPalette)
        XCTAssertFalse(shell.showsQuickFind)
        XCTAssertFalse(shell.showsQuickComposer)
        XCTAssertNil(shell.quickAddTarget)
        XCTAssertFalse(shell.showsSettings)
        XCTAssertFalse(shell.dismissTransientOverlays())
    }

    func testCommandCatalogIncludesGlobalCreationCommandsInAnyModule() {
        let commands = CommandPaletteCatalog.commands(for: .analytics, language: .arabic)
        let targets: [QuickAddTarget] = [.task, .habit, .goal, .finance, .sleep, .knowledge]

        for target in targets {
            XCTAssertTrue(
                commands.contains { $0.action == .create(target) },
                "Missing global creation command for \(target.rawValue)"
            )
        }
    }
}
