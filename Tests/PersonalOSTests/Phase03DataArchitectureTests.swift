import XCTest
import SwiftData
@testable import PersonalOS

/// اختبارات Phase 03: اليوم المنطقي، فترات الجدول، منع التكرار، والهجرة.
@MainActor
final class Phase03DataArchitectureTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = AppModelContainer.make(inMemory: true)
        context = container.mainContext

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        calendar.locale = Locale(identifier: "ar_SA")
        calendar.firstWeekday = 1
        self.calendar = calendar
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        calendar = nil
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func key(_ year: Int, _ month: Int, _ day: Int) -> DayKey {
        DayKey(year: year, month: month, day: day)
    }

    @discardableResult
    private func makeHabit(
        _ name: String = "عادة",
        createdAt: DayKey,
        weekdays: [Int] = [1, 2, 3, 4, 5, 6, 7]
    ) -> Habit {
        let habit = Habit(name: name, targetWeekdays: weekdays, createdAt: date(createdAt.year, createdAt.month, createdAt.day))
        habit.createdDayKey = createdAt.rawValue
        context.insert(habit)
        return habit
    }

    // MARK: - DayKey

    func testDayKeyRawValueRoundTrip() {
        let day = key(2026, 3, 9)
        XCTAssertEqual(day.rawValue, "2026-03-09")
        XCTAssertEqual(DayKey(rawValue: "2026-03-09"), day)
        XCTAssertNil(DayKey(rawValue: "2026-13-01"))
        XCTAssertNil(DayKey(rawValue: "not-a-day"))
    }

    func testDayKeyAddingAcrossDST() {
        // 2026-03-08 هو يوم التحول الصيفي في أمريكا.
        let start = key(2026, 3, 7)
        XCTAssertEqual(start.adding(days: 1), key(2026, 3, 8))
        XCTAssertEqual(start.adding(days: 2), key(2026, 3, 9))
        XCTAssertEqual(key(2026, 3, 8).weekday, 1) // الأحد
    }

    func testDayKeyWeekdayMatchesGregorianCalendar() {
        let day = key(2026, 1, 5) // الاثنين
        XCTAssertEqual(day.weekday, 2)
        XCTAssertEqual(calendar.component(.weekday, from: date(2026, 1, 5)), 2)
    }

    func testLogDayKeySurvivesTimeZoneChange() {
        let riyadh = TimeZone(identifier: "Asia/Riyadh")!
        let honolulu = TimeZone(identifier: "Pacific/Honolulu")!
        let day = key(2026, 1, 10)

        let log = HabitLog(dayKey: day, timeZone: riyadh)
        XCTAssertEqual(log.dayKey, "2026-01-10")

        // نفس اللحظة تُفسَّر في هونولولو كيوم سابق، لكن المفتاح المخزّن لا يتغير.
        XCTAssertEqual(DayKey(date: log.date, timeZone: honolulu).rawValue, "2026-01-09")
        XCTAssertEqual(log.day, day)
    }

    // MARK: - Uniqueness

    func testToggleKeepsSingleLogPerDay() {
        let habit = makeHabit(createdAt: key(2026, 1, 1))
        let day = key(2026, 1, 10)

        habit.toggle(on: day, in: context)
        habit.toggle(on: day, in: context)
        habit.toggle(on: day, in: context)
        try? context.save()

        XCTAssertEqual(habit.logs.filter { $0.day == day }.count, 1)
        XCTAssertTrue(habit.isCompleted(on: day))
    }

    func testDedupeKeepsEarliestLog() {
        let habit = makeHabit(createdAt: key(2026, 1, 1))
        let day = key(2026, 1, 10)

        let early = HabitLog(dayKey: day)
        context.insert(early)
        early.habit = habit

        let late = HabitLog(dayKey: day)
        late.date = late.date.addingTimeInterval(3600)
        context.insert(late)
        late.habit = habit

        try? context.save()
        XCTAssertEqual(habit.logs.count, 2)

        let removed = HabitLogService.dedupe(habit, in: context)
        try? context.save()

        XCTAssertEqual(removed, 1)
        XCTAssertEqual(habit.logs.count, 1)
        XCTAssertEqual(habit.logs.first?.id, early.id)
    }

    // MARK: - Schedule periods

    func testSchedulePeriodPreservesHistory() {
        let habit = makeHabit(createdAt: key(2026, 1, 1), weekdays: [2]) // الاثنين
        habit.seedInitialSchedulePeriod(in: context)

        let monday = key(2026, 1, 5)
        let tuesday = key(2026, 1, 6)

        XCTAssertTrue(habit.isScheduled(on: monday))
        XCTAssertFalse(habit.isScheduled(on: tuesday))

        habit.updateSchedule(to: [3], on: tuesday, in: context) // الثلاثاء

        XCTAssertTrue(habit.isScheduled(on: monday), "الماضي يجب أن يبقى على جدول الاثنين")
        XCTAssertTrue(habit.isScheduled(on: tuesday), "الجدول الجديد يسري من يوم التعديل")
        XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 13)))
    }

    func testSameDayScheduleEditUpdatesOnePeriod() {
        let habit = makeHabit(createdAt: key(2026, 1, 1), weekdays: [2])
        habit.seedInitialSchedulePeriod(in: context)

        let day = key(2026, 1, 6)
        habit.updateSchedule(to: [3], on: day, in: context)
        habit.updateSchedule(to: [4], on: day, in: context)

        XCTAssertEqual(habit.schedulePeriods.count, 2) // فترة البداية + فترة اليوم
        XCTAssertEqual(habit.scheduleWeekdays(on: day), [4])
    }

    func testEmptyScheduleMeansEveryDay() {
        let habit = makeHabit(createdAt: key(2026, 1, 1), weekdays: [])
        habit.seedInitialSchedulePeriod(in: context)

        for offset in 0..<7 {
            XCTAssertTrue(habit.isScheduled(on: key(2026, 1, 5).adding(days: offset)))
        }
    }

    // MARK: - Reports and export

    func testReportUsesInjectedNow() {
        let habit = makeHabit(createdAt: key(2026, 1, 1))
        HabitLogService.insertLog(for: habit, on: key(2026, 1, 10), in: context)

        let report = [habit].report(now: date(2026, 1, 12), calendar: calendar)

        XCTAssertEqual(report.today.done, 0)
        XCTAssertEqual(report.today.total, 1)
        XCTAssertEqual(report.last7.done, 1)
        XCTAssertEqual(report.last7.total, 7)
    }

    func testCSVUsesGregorianDayKeys() {
        let habit = makeHabit(createdAt: key(2026, 1, 1))
        let data = ReportExporter.csvData(
            habits: [habit],
            groups: [],
            now: date(2026, 1, 12),
            calendar: calendar
        )
        let text = String(decoding: data, as: UTF8.self)

        XCTAssertTrue(text.contains("2026-01-12"))
        XCTAssertTrue(text.contains("2026-01-01"))
    }

    func testReminderFireDateHonorsWallClockAcrossDST() {
        let newYork = TimeZone(identifier: "America/New_York")!
        let newYorkCalendar = Calendar.gregorian(timeZone: newYork)
        let dstDay = key(2026, 3, 8)

        let fire = HabitReminder.fireDate(minutes: 8 * 60, on: dstDay, calendar: newYorkCalendar)
        XCTAssertNotNil(fire)

        let components = newYorkCalendar.dateComponents([.hour, .minute], from: fire!)
        XCTAssertEqual(components.hour, 8)
        XCTAssertEqual(components.minute, 0)

        // الطريقة القديمة (إضافة 480 دقيقة إلى منتصف الليل) تعطي 09:00 في هذا اليوم.
        let midnight = newYorkCalendar.startOfDay(for: dstDay.date(in: newYork))
        let oldStyle = newYorkCalendar.date(byAdding: .minute, value: 8 * 60, to: midnight)!
        XCTAssertEqual(newYorkCalendar.component(.hour, from: oldStyle), 9)
    }

    // MARK: - Migration

    func testV1StoreMigratesToCurrentSchema() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pos-migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = directory.appendingPathComponent("store.sqlite")
        let createdAt = date(2026, 1, 1)
        let logDate = date(2026, 1, 5)

        // 1) إنشاء مخزن V1 قديم بسجلين مكررين في اليوم نفسه.
        let v1Schema = Schema(versionedSchema: AppSchemaV1.self)
        let v1Configuration = ModelConfiguration(schema: v1Schema, url: url, cloudKitDatabase: .none)
        let v1Container = try ModelContainer(
            for: v1Schema,
            migrationPlan: nil,
            configurations: [v1Configuration]
        )
        let v1Context = ModelContext(v1Container)

        let oldHabit = AppSchemaV1.Habit()
        oldHabit.name = "قراءة"
        oldHabit.targetWeekdays = [2, 4]
        oldHabit.createdAt = createdAt
        v1Context.insert(oldHabit)

        let firstLog = AppSchemaV1.HabitLog()
        firstLog.date = calendar.startOfDay(for: logDate)
        v1Context.insert(firstLog)
        firstLog.habit = oldHabit

        let duplicateLog = AppSchemaV1.HabitLog()
        duplicateLog.date = calendar.startOfDay(for: logDate)
        v1Context.insert(duplicateLog)
        duplicateLog.habit = oldHabit

        try v1Context.save()

        // 2) فتح المخزن نفسه بأحدث نسخة مع خطة الهجرة.
        let currentSchema = Schema(versionedSchema: AppSchemaV4.self)
        let currentConfiguration = ModelConfiguration(schema: currentSchema, url: url, cloudKitDatabase: .none)
        let currentContainer = try ModelContainer(
            for: currentSchema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [currentConfiguration]
        )
        let currentContext = ModelContext(currentContainer)

        let habits = try currentContext.fetch(FetchDescriptor<Habit>())
        let logs = try currentContext.fetch(FetchDescriptor<HabitLog>())
        let periods = try currentContext.fetch(FetchDescriptor<HabitSchedulePeriod>())

        XCTAssertEqual(habits.count, 1)
        XCTAssertEqual(logs.count, 1, "يجب أن تُزال السجلات المكررة أثناء الهجرة")
        XCTAssertEqual(periods.count, 1, "يجب إنشاء فترة جدول أولية")

        let expectedCreatedDay = DayKey(date: createdAt, timeZone: .current).rawValue
        let expectedLogDay = DayKey(date: firstLog.date, timeZone: .current).rawValue

        XCTAssertEqual(habits.first?.createdDayKey, expectedCreatedDay)
        XCTAssertEqual(periods.first?.startDayKey, expectedCreatedDay)
        XCTAssertEqual(periods.first?.weekdays, [2, 4])
        XCTAssertEqual(logs.first?.dayKey, expectedLogDay)
    }
}
