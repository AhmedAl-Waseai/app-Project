import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase11Tests: XCTestCase {

    private var containers: [ModelContainer] = []

    override func tearDownWithError() throws {
        containers.removeAll()
        try super.tearDownWithError()
    }

    private func makeContext() -> ModelContext {
        let container = AppModelContainer.make(inMemory: true)
        containers.append(container)
        return container.mainContext
    }

    private func cleanDefaults(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testLanguageAndLayoutDirection() {
        XCTAssertEqual(AppLanguage.arabic.layoutDirection, .rightToLeft)
        XCTAssertEqual(AppLanguage.english.layoutDirection, .leftToRight)
        XCTAssertEqual(AppLanguage.arabic.locale.identifier, AppLocale.arabic.identifier)
        XCTAssertEqual(AppLanguage.english.locale.identifier, AppLocale.english.identifier)
    }

    func testQuietHoursOvernightAndDaytime() {
        let overnight = QuietHoursConfig(isEnabled: true, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertTrue(overnight.contains(minutes: 23 * 60))
        XCTAssertTrue(overnight.contains(minutes: 2 * 60))
        XCTAssertFalse(overnight.contains(minutes: 10 * 60))
        XCTAssertFalse(overnight.contains(minutes: 7 * 60))

        let daytime = QuietHoursConfig(isEnabled: true, startMinutes: 13 * 60, endMinutes: 15 * 60)
        XCTAssertTrue(daytime.contains(minutes: 14 * 60))
        XCTAssertFalse(daytime.contains(minutes: 16 * 60))

        let disabled = QuietHoursConfig(isEnabled: false, startMinutes: 22 * 60, endMinutes: 7 * 60)
        XCTAssertFalse(disabled.contains(minutes: 23 * 60))
    }

    func testMultipleRemindersPersistenceAndCandidateFiltering() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Phase11.Reminders")

        let habit = Habit(name: "شرب الماء", reminderMinutes: 9 * 60)
        context.insert(habit)
        HabitReminderPersistence.setExtraReminders([14 * 60, 23 * 60, 14 * 60], for: habit.id, defaults: defaults)

        let all = HabitReminderPersistence.allReminders(for: habit, defaults: defaults)
        XCTAssertEqual(all, [9 * 60, 14 * 60, 23 * 60])

        // تفعيل ساعات الهدوء 22:00 - 07:00 يجب أن يستبعد 23:00
        defaults.set(true, forKey: AppSettingsKeys.quietHoursEnabled)
        defaults.set(22 * 60, forKey: AppSettingsKeys.quietStartMinutes)
        defaults.set(7 * 60, forKey: AppSettingsKeys.quietEndMinutes)

        let calendar = Calendar.gregorian()
        let morning = calendar.date(bySettingHour: 7, minute: 30, second: 0, of: .now)!
        let candidates = HabitReminder.candidates(
            habits: [habit],
            now: morning,
            calendar: calendar,
            limit: 60,
            defaults: defaults
        )

        XCTAssertFalse(candidates.contains(where: { $0.minutes == 23 * 60 }))
        XCTAssertTrue(candidates.contains(where: { $0.minutes == 9 * 60 }))
        XCTAssertTrue(candidates.contains(where: { $0.minutes == 14 * 60 }))

        // أرشفة العادة تستبعدها من الجدولة
        HabitManagementPersistence.setArchived(true, for: habit.id, defaults: defaults)
        let archivedCandidates = HabitReminder.candidates(
            habits: [habit],
            now: morning,
            calendar: calendar,
            limit: 60,
            defaults: defaults
        )
        XCTAssertTrue(archivedCandidates.isEmpty)
    }

    func testBackupV3RoundTripPreservesHabitsAndRoutines() throws {
        let context = makeContext()
        let habit = Habit(name: "قراءة", reminderMinutes: 8 * 60)
        context.insert(habit)
        habit.seedInitialSchedulePeriod(in: context)
        let config = HabitConfig(habitID: habit.id, kindRaw: HabitConfig.kindDuration, targetCount: 25, unit: "دقيقة")
        context.insert(config)
        try context.save()

        let data = try BackupService.export(from: context)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(BackupFile.self, from: data)
        XCTAssertEqual(decoded.version, BackupFile.currentVersion)
        XCTAssertEqual(decoded.habits.first?.kindRaw, HabitConfig.kindDuration)

        let targetContext = makeContext()
        let summary = try BackupService.restore(data, into: targetContext)
        XCTAssertEqual(summary.habitsAdded, 1)

        let restoredConfigs = try targetContext.fetch(FetchDescriptor<HabitConfig>())
        XCTAssertEqual(restoredConfigs.first?.kind, .duration)
        XCTAssertEqual(restoredConfigs.first?.targetCount, 25)
    }

    func testSmartEngineMomentumConflictsAndNextBestAction() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Phase11.SmartEngine")
        let today = DayKey.today(calendar: .gregorian())

        let h1 = Habit(name: "قراءة", reminderMinutes: 8 * 60)
        h1.createdDayKey = today.adding(days: -5).rawValue
        let h2 = Habit(name: "تأمل", reminderMinutes: 8 * 60 + 10)
        h2.createdDayKey = today.adding(days: -5).rawValue
        context.insert(h1)
        context.insert(h2)
        h1.seedInitialSchedulePeriod(in: context)
        h2.seedInitialSchedulePeriod(in: context)

        // سلسلة 3 أيام لـ h1 تجعلها أولوية اليوم
        h1.toggle(on: today.adding(days: -3), in: context)
        h1.toggle(on: today.adding(days: -2), in: context)
        h1.toggle(on: today.adding(days: -1), in: context)

        let conflicts = HabitSmartEngine.reminderConflicts(in: [h1, h2], thresholdMinutes: 15, defaults: defaults)
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.gapMinutes, 10)

        let momentum = HabitSmartEngine.momentumScore(for: h1, endingOn: today)
        XCTAssertGreaterThan(momentum, 0)

        let action = HabitSmartEngine.nextBestAction(
            habits: [h1, h2],
            tasks: [],
            routines: [],
            routineLogs: [:],
            defaults: defaults
        )
        XCTAssertEqual(action.kind, .atRiskHabit(h1.id))
    }
}
