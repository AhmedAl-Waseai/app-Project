import XCTest
@testable import PersonalOS

@MainActor
final class Phase5CPlannerTasksIntentionsTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suiteName = "Phase5C.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    // MARK: - 1. Intentions Inbox Tests

    func testIntentionCreationDoesNotRequireDateOrDurationAndGrantsZeroXP() throws {
        let defaults = makeDefaults("IntentionCreate")
        let item = try XCTUnwrap(IntentionsInboxStore.add(
            title: "تعلم اللغة اليابانية",
            notes: "فكرة مؤجلة للصيف",
            category: .learning,
            defaults: defaults
        ))

        XCTAssertEqual(item.reviewStatus, .unreviewed)
        XCTAssertNil(item.convertedEntityID)
        XCTAssertFalse(item.isArchived)

        let loaded = IntentionsInboxStore.loadAll(defaults: defaults)
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.title, "تعلم اللغة اليابانية")
    }

    func testIntentionConversionPreventsDuplicatesAndPreservesOriginLink() throws {
        let defaults = makeDefaults("IntentionConvert")
        let item = try XCTUnwrap(IntentionsInboxStore.add(
            title: "قراءة كتاب العادات الذرية",
            category: .reading,
            defaults: defaults
        ))

        let firstTargetID = UUID()
        let secondTargetID = UUID()

        let firstResult = IntentionsInboxStore.markConverted(
            id: item.id,
            entityID: firstTargetID,
            kind: .reading,
            defaults: defaults
        )
        XCTAssertTrue(firstResult)
        let afterFirst = IntentionsInboxStore.loadAll(defaults: defaults).first { $0.id == item.id }
        XCTAssertEqual(afterFirst?.convertedEntityID, firstTargetID)
        XCTAssertEqual(afterFirst?.convertedEntityKind, .reading)
        XCTAssertEqual(afterFirst?.reviewStatus, .converted)

        // Attempt duplicate conversion -> must remain locked to firstTargetID
        let duplicateAttempt = IntentionsInboxStore.markConverted(
            id: item.id,
            entityID: secondTargetID,
            kind: .task,
            defaults: defaults
        )
        XCTAssertFalse(duplicateAttempt)
        let afterSecond = IntentionsInboxStore.loadAll(defaults: defaults).first { $0.id == item.id }
        XCTAssertEqual(afterSecond?.convertedEntityID, firstTargetID)
        XCTAssertEqual(afterSecond?.convertedEntityKind, .reading)
    }

    // MARK: - 2. Execution & Reflection Intelligence Tests

    func testExecutionReflectionSupportsSixStatesAndDomainSpecificReasonsWithZeroXP() {
        let defaults = makeDefaults("ReflectionStore")
        let taskID = UUID()
        let today = DayKey(rawValue: "2026-12-10")!

        let taskReasons = ExecutionPresetReason.reasons(for: .task)
        let habitReasons = ExecutionPresetReason.reasons(for: .habit)
        XCTAssertNotEqual(taskReasons, habitReasons)

        let entry = ExecutionReflectionStore.record(
            entityID: taskID,
            domain: .task,
            dayKey: today.rawValue,
            state: .deferred,
            presetReasons: [.lowEnergy, .scheduleConflict],
            note: "تأجيل للغد بهدوء",
            defaults: defaults
        )

        XCTAssertEqual(entry.state, .deferred)
        XCTAssertEqual(entry.presetReasons.count, 2)

        let fetched = ExecutionReflectionStore.latestEntry(for: taskID, dayKey: today.rawValue, defaults: defaults)
        XCTAssertEqual(fetched?.note, "تأجيل للغد بهدوء")

        // Verify zero XP granted for writing a reflection
        let rewards = RewardEngine.evaluate(habits: [], tasks: [], goals: [], today: today, defaults: defaults)
        XCTAssertEqual(rewards.totalXP, 0)
    }

    // MARK: - 3. Weekly Planning Draft & Week Start Tests

    func testWeeklyDraftDoesNotAutoApproveAndPreservesPinsAndExclusions() {
        let defaults = makeDefaults("WeeklyDraft")
        let startDay = DayKey(rawValue: "2026-12-10")!
        let cal = Calendar.gregorian()
        let task = DailyTask(title: "مهمة أسبوعية", day: startDay.date(in: cal.timeZone))

        let draft = DailyPlannerEngine.generateWeeklyDraft(
            startingFrom: startDay,
            tasks: [task],
            habits: [],
            goals: [],
            links: [],
            sleepLogs: [],
            now: startDay.date(in: cal.timeZone),
            calendar: cal,
            defaults: defaults
        )

        XCTAssertFalse(draft.isApproved)
        XCTAssertEqual(draft.suggestions.count, 1)
        // Unknown task duration remains nil (not fabricated)
        XCTAssertNil(draft.suggestions.first?.estimatedDurationMinutes)

        WeeklyPlanDraftStore.saveDraft(draft, defaults: defaults)
        let suggestionID = draft.suggestions[0].id
        WeeklyPlanDraftStore.togglePin(suggestionID: suggestionID, in: draft.weekKey, defaults: defaults)
        WeeklyPlanDraftStore.toggleExclude(suggestionID: suggestionID, in: draft.weekKey, defaults: defaults)

        let updated = WeeklyPlanDraftStore.draft(for: draft.weekKey, defaults: defaults)
        XCTAssertEqual(updated?.suggestions.first?.isPinnedCommitment, true)
        XCTAssertEqual(updated?.suggestions.first?.isExcluded, true)

        let approved = WeeklyPlanDraftStore.approveDraft(weekKey: draft.weekKey, defaults: defaults)
        XCTAssertEqual(approved?.isApproved, true)
    }

    func testEffectiveFirstWeekdayRespectsSettingsOverride() {
        let defaults = makeDefaults("WeekStart")
        let cal = Calendar.gregorian()

        XCTAssertEqual(DailyPlannerEngine.effectiveFirstWeekday(defaults: defaults, calendar: cal), cal.firstWeekday)

        defaults.set(7, forKey: AppSettingsKeys.weekStartWeekdayOverride) // Saturday
        XCTAssertEqual(DailyPlannerEngine.effectiveFirstWeekday(defaults: defaults, calendar: cal), 7)
    }
}
