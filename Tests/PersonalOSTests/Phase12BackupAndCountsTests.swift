import XCTest
import SwiftData
@testable import PersonalOS

@MainActor
final class Phase12BackupAndCountsTests: XCTestCase {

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

    func testFinancialBackupRoundTripAndMergeOnlyRestore() throws {
        let source = makeContext()
        let defaults = cleanDefaults("Phase12.FinanceBackup")

        let cashAccount = FinanceAccount(name: "نقدي", kind: .cash, initialBalance: 5000)
        let bankAccount = FinanceAccount(name: "البنك", kind: .bank, initialBalance: 20000)
        source.insert(cashAccount)
        source.insert(bankAccount)

        let foodCat = FinanceCategory(
            key: "food", nameAr: "طعام", nameEn: "Food",
            kind: .expense, icon: "fork.knife", colorName: "orange", isSystem: true
        )
        source.insert(foodCat)

        let tx1 = FinanceTransaction(
            type: .expense, amount: 1500, title: "غداء",
            categoryID: foodCat.id, accountID: cashAccount.id
        )
        let tx2 = FinanceTransaction(
            type: .income, amount: 8000, title: "دفعة عميل",
            accountID: bankAccount.id
        )
        source.insert(tx1)
        source.insert(tx2)

        let dayStatus = FinanceDayStatus(dayKey: "2026-12-01", status: .noWork, notes: "إجازة")
        let rule = FinanceCategorizationRule(normalizedKeyword: "غداء", categoryID: foodCat.id, transactionType: .expense)
        let budget = FinanceBudget(categoryID: foodCat.id, monthlyLimit: 30000)
        let obligation = FinanceObligation(title: "إيجار", amount: 50000)
        source.insert(dayStatus)
        source.insert(rule)
        source.insert(budget)
        source.insert(obligation)

        try source.save()

        let data = try BackupService.export(from: source, defaults: defaults)
        let target = makeContext()
        let existingTask = DailyTask(title: "مهمة سابقة")
        target.insert(existingTask)
        try target.save()

        let targetDefaults = cleanDefaults("Phase12.FinanceBackupTarget")
        let summary = try BackupService.restore(data, into: target, defaults: targetDefaults)

        XCTAssertEqual(summary.financeAccountsAdded, 2)
        XCTAssertEqual(summary.financeCategoriesAdded, 1)
        XCTAssertEqual(summary.financeTransactionsAdded, 2)
        XCTAssertEqual(summary.financeDayStatusesAdded, 1)
        XCTAssertEqual(summary.financeRulesAdded, 1)
        XCTAssertEqual(summary.financeBudgetsAdded, 1)
        XCTAssertEqual(summary.financeObligationsAdded, 1)

        // لم تُحذف البيانات الموجودة مسبقاً
        let tasks = try target.fetch(FetchDescriptor<DailyTask>())
        XCTAssertEqual(tasks.count, 1)

        let restoredTx = try target.fetch(FetchDescriptor<FinanceTransaction>())
        XCTAssertEqual(restoredTx.count, 2)
        let restoredAccounts = try target.fetch(FetchDescriptor<FinanceAccount>())
        XCTAssertEqual(restoredAccounts.reduce(0) { $0 + $1.initialBalance }, 25000)
    }

    func testBackupV4CompatibilityAndUserDefaultsMetadataRoundTrip() throws {
        let v4Payload = """
        {
          "format": "personal-os-backup",
          "version": 4,
          "exportedAt": "2026-12-01T10:00:00Z",
          "groups": [],
          "habits": [],
          "tasks": [],
          "goals": [],
          "goalLinks": []
        }
        """.data(using: .utf8)!

        let v4Target = makeContext()
        let v4Defaults = cleanDefaults("Phase12.V4Compat")
        let v4Summary = try BackupService.restore(v4Payload, into: v4Target, defaults: v4Defaults)
        XCTAssertTrue(v4Summary.isEmpty)

        // اختبار تصدير واستيراد بيانات UserDefaults
        let source = makeContext()
        let srcDefaults = cleanDefaults("Phase12.MetaSrc")

        let task = DailyTask(title: "مراجعة المشروع")
        let habit = Habit(name: "قراءة")
        source.insert(task)
        source.insert(habit)
        try source.save()

        TaskPlanMetaStore.save(
            TaskPlanMetaStore.Meta(reminderMinutes: 15 * 60 + 30, estimatedMinutes: 45),
            for: task.id,
            defaults: srcDefaults
        )
        var pinData = Data()
        DailyPriorityStore.setTask(task.id, pinned: true, in: &pinData)
        DailyPriorityStore.setHabit(habit.id, pinned: true, in: &pinData)
        srcDefaults.set(pinData, forKey: DailyPriorityStore.storageKey)

        var iconData = Data()
        TaskIconStore.setIcon("laptopcomputer", for: task.id, in: &iconData)
        srcDefaults.set(iconData, forKey: TaskIconStore.storageKey)

        HabitManagementPersistence.setWeeklyTarget(5, for: habit.id, defaults: srcDefaults)
        HabitManagementPersistence.setPlannedRestWeekdays([6], for: habit.id, defaults: srcDefaults)

        let exported = try BackupService.export(from: source, defaults: srcDefaults)

        let dst = makeContext()
        let dstDefaults = cleanDefaults("Phase12.MetaDst")
        _ = try BackupService.restore(exported, into: dst, defaults: dstDefaults)

        let restoredMeta = TaskPlanMetaStore.load(for: task.id, defaults: dstDefaults)
        XCTAssertEqual(restoredMeta.reminderMinutes, 15 * 60 + 30)
        XCTAssertEqual(restoredMeta.estimatedMinutes, 45)

        let restoredPins = DailyPriorityStore.decode(dstDefaults.data(forKey: DailyPriorityStore.storageKey) ?? Data())
        XCTAssertTrue(restoredPins.taskIDs.contains(task.id))
        XCTAssertTrue(restoredPins.habitIDs.contains(habit.id))

        let restoredIcon = TaskIconStore.icon(for: task.id, in: dstDefaults.data(forKey: TaskIconStore.storageKey) ?? Data())
        XCTAssertEqual(restoredIcon, "laptopcomputer")
        XCTAssertEqual(HabitManagementPersistence.weeklyTarget(for: habit.id, defaults: dstDefaults), 5)
    }

    func testArchivedHabitsExcludedConsistentlyAcrossCountsAndReports() throws {
        let context = makeContext()
        let defaults = cleanDefaults("Phase12.CountParity")
        let today = DayKey.today(calendar: .gregorian())

        let active = Habit(name: "عادة نشطة")
        active.createdDayKey = today.rawValue
        let archived = Habit(name: "عادة مؤرشفة")
        archived.createdDayKey = today.rawValue
        context.insert(active)
        context.insert(archived)
        active.seedInitialSchedulePeriod(in: context)
        archived.seedInitialSchedulePeriod(in: context)
        try context.save()

        HabitManagementPersistence.setArchived(true, for: archived.id, defaults: defaults)

        let allHabits = [active, archived]
        let progress = allHabits.dailyProgress(on: today, defaults: defaults)
        let report = allHabits.report(defaults: defaults)

        XCTAssertEqual(progress.total, 1)
        XCTAssertEqual(report.today.total, 1)
        XCTAssertEqual(report.totalHabits, 1)
    }
}
