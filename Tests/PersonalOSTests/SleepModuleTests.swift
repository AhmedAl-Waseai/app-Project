import XCTest
import SwiftData
@testable import PersonalOS

/// اختبارات وحدة تتبع النوم: التسجيل اليدوي، التعديل، عبور منتصف الليل،
/// التوقيت الصيفي (DST)، منع التداخل، استيراد HealthKit ومنع التكرار،
/// المتوسطات والانتظام، والترحيل من V4 إلى V5.
@MainActor
final class SleepModuleTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var riyadhCalendar: Calendar!

    override func setUpWithError() throws {
        try super.setUpWithError()
        container = AppModelContainer.make(inMemory: true)
        context = container.mainContext
        riyadhCalendar = Calendar.gregorian(timeZone: TimeZone(identifier: "Asia/Riyadh")!)
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        riyadhCalendar = nil
        try super.tearDownWithError()
    }

    private func makeDate(
        _ year: Int, _ month: Int, _ day: Int,
        hour: Int, minute: Int,
        calendar: Calendar
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        ))!
    }

    // MARK: - 1. Manual Logging, Editing & Midnight Crossing

    func testManualLogAcrossMidnightAndEdit() throws {
        let bed = makeDate(2026, 12, 3, hour: 23, minute: 30, calendar: riyadhCalendar)
        let wake = makeDate(2026, 12, 4, hour: 7, minute: 0, calendar: riyadhCalendar)

        let log = try SleepStoreService.createLog(
            bedtime: bed,
            wakeTime: wake,
            qualityRating: 4,
            notes: "نوم مريح",
            source: .manual,
            timeZone: riyadhCalendar.timeZone,
            in: context
        )

        XCTAssertEqual(log.durationMinutes, 450)
        XCTAssertEqual(log.dayKey, "2026-12-04")
        XCTAssertEqual(log.source, .manual)
        XCTAssertEqual(log.qualityRating, 4)

        // تعديل السجل بإضافة استيقاظ ليلي لمدة 20 دقيقة
        let awakeStart = makeDate(2026, 12, 4, hour: 3, minute: 0, calendar: riyadhCalendar)
        let awakeEnd = makeDate(2026, 12, 4, hour: 3, minute: 20, calendar: riyadhCalendar)
        try SleepStoreService.updateLog(
            log,
            bedtime: bed,
            wakeTime: wake,
            qualityRating: 3,
            notes: "استيقاظ قصير",
            interruptions: [SleepInterruption(startTime: awakeStart, endTime: awakeEnd)],
            timeZone: riyadhCalendar.timeZone,
            in: context
        )

        XCTAssertEqual(log.durationMinutes, 430)
        XCTAssertEqual(log.qualityRating, 3)
        XCTAssertEqual(log.totalInterruptionMinutes, 20)
    }

    // MARK: - 2. Daylight Saving Time (DST)

    func testDurationAcrossSpringForwardDST() throws {
        // 2026-03-08 في نيويورك يتقدم التوقيت الصيفي ساعة عند 2:00 صباحاً.
        let ny = TimeZone(identifier: "America/New_York")!
        let nyCal = Calendar.gregorian(timeZone: ny)
        let bed = makeDate(2026, 3, 7, hour: 23, minute: 0, calendar: nyCal)
        let wake = makeDate(2026, 3, 8, hour: 7, minute: 0, calendar: nyCal)

        let mins = try SleepCalculationService.validateAndComputeDuration(bedtime: bed, wakeTime: wake)
        XCTAssertEqual(mins, 420, "يجب أن يكون صافي النوم 7 ساعات (420 دقيقة) بسبب التوقيت الصيفي")
    }

    func testWallClockTargetDateAcrossDST() {
        let ny = TimeZone(identifier: "America/New_York")!
        let nyCal = Calendar.gregorian(timeZone: ny)
        let dstDay = DayKey(year: 2026, month: 3, day: 8)
        let wakeDate = SleepCalculationService.wallClockDate(on: dstDay, minutes: 7 * 60, calendar: nyCal)
        let comps = nyCal.dateComponents([.hour, .minute], from: wakeDate)
        XCTAssertEqual(comps.hour, 7)
        XCTAssertEqual(comps.minute, 0)
    }

    // MARK: - 3. Overlap & Illogical Validation

    func testRejectsIllogicalAndOverlappingLogs() throws {
        let bed = makeDate(2026, 12, 3, hour: 23, minute: 0, calendar: riyadhCalendar)
        let wake = makeDate(2026, 12, 4, hour: 7, minute: 0, calendar: riyadhCalendar)

        // استيقاظ قبل النوم
        XCTAssertThrowsError(
            try SleepStoreService.createLog(bedtime: wake, wakeTime: bed, in: context)
        ) { error in
            XCTAssertEqual(error as? SleepValidationError, .wakeBeforeBedtime)
        }

        // مدة أقل من 10 دقائق
        XCTAssertThrowsError(
            try SleepStoreService.createLog(
                bedtime: bed,
                wakeTime: bed.addingTimeInterval(5 * 60),
                in: context
            )
        )

        // حفظ سجل صحيح أولاً
        try SleepStoreService.createLog(bedtime: bed, wakeTime: wake, timeZone: riyadhCalendar.timeZone, in: context)

        // محاولة تسجيل فترة متداخلة (06:00 - 09:00)
        let overlapBed = makeDate(2026, 12, 4, hour: 6, minute: 0, calendar: riyadhCalendar)
        let overlapWake = makeDate(2026, 12, 4, hour: 9, minute: 0, calendar: riyadhCalendar)
        XCTAssertThrowsError(
            try SleepStoreService.createLog(bedtime: overlapBed, wakeTime: overlapWake, timeZone: riyadhCalendar.timeZone, in: context)
        ) { error in
            if case .overlappingLog = error as? SleepValidationError {
                // متوقع
            } else {
                XCTFail("Expected overlappingLog error, got \(error)")
            }
        }
    }

    // MARK: - 4. HealthKit Deduplication & Manual Preservation

    func testHealthKitMergePreventsDuplicatesAndPreservesManual() throws {
        let manualBed = makeDate(2026, 12, 2, hour: 23, minute: 0, calendar: riyadhCalendar)
        let manualWake = makeDate(2026, 12, 3, hour: 6, minute: 30, calendar: riyadhCalendar)
        try SleepStoreService.createLog(
            bedtime: manualBed,
            wakeTime: manualWake,
            source: .manual,
            timeZone: riyadhCalendar.timeZone,
            in: context
        )

        let hkSession1 = HealthKitSleepSession(
            sessionKey: "hk-1",
            bedtime: makeDate(2026, 12, 3, hour: 23, minute: 30, calendar: riyadhCalendar),
            wakeTime: makeDate(2026, 12, 4, hour: 7, minute: 30, calendar: riyadhCalendar),
            netSleepMinutes: 480,
            sourceName: "Apple Watch",
            interruptions: [],
            stagesSummary: [SleepStageSummary(stage: .asleepDeep, minutes: 90)]
        )
        let overlappingHK = HealthKitSleepSession(
            sessionKey: "hk-overlap",
            bedtime: manualBed,
            wakeTime: manualWake,
            netSleepMinutes: 450,
            sourceName: "iPhone",
            interruptions: [],
            stagesSummary: nil
        )

        let first = try SleepStoreService.mergeHealthKitSessions([hkSession1, overlappingHK], timeZone: riyadhCalendar.timeZone, in: context)
        XCTAssertEqual(first.added, 1)
        XCTAssertEqual(first.skippedOverlaps, 1)

        // إعادة المزامنة لا تضيف تكراراً
        let second = try SleepStoreService.mergeHealthKitSessions([hkSession1], timeZone: riyadhCalendar.timeZone, in: context)
        XCTAssertEqual(second.added, 0)
        XCTAssertEqual(second.updated, 0)

        let all = try context.fetch(FetchDescriptor<SleepLog>())
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all.first(where: { $0.source == .manual })?.durationMinutes, 450)
    }

    // MARK: - 5. Averages, Circular Consistency & Insights

    func testCircularConsistencyAcrossMidnightAndAverages() {
        // 23:50 (1430) و 00:10 (10) متقاربان بفارق 20 دقيقة فقط حول منتصف الليل!
        let score = SleepAnalyticsService.consistencyScore(minutes: [1430, 10, 1435, 5])
        XCTAssertNotNil(score)
        XCTAssertGreaterThan(score ?? 0, 85)
    }

    // MARK: - 6. Migration V4 -> V5

    func testV4StoreMigratesSafelyToV5() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pos-v4-v5-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = dir.appendingPathComponent("store.sqlite")
        let v4Schema = Schema(versionedSchema: AppSchemaV4.self)
        let v4Config = ModelConfiguration(schema: v4Schema, url: url, cloudKitDatabase: .none)
        let v4Container = try ModelContainer(for: v4Schema, migrationPlan: nil, configurations: [v4Config])
        let v4Context = ModelContext(v4Container)
        v4Context.insert(DailyTask(title: "مهمة قائمة", day: .now))
        try v4Context.save()

        let v5Schema = Schema(versionedSchema: AppSchemaV5.self)
        let v5Config = ModelConfiguration(schema: v5Schema, url: url, cloudKitDatabase: .none)
        let v5Container = try ModelContainer(for: v5Schema, migrationPlan: AppMigrationPlan.self, configurations: [v5Config])
        let v5Context = ModelContext(v5Container)

        let tasks = try v5Context.fetch(FetchDescriptor<DailyTask>())
        XCTAssertEqual(tasks.count, 1)
        XCTAssertEqual(tasks.first?.title, "مهمة قائمة")
    }
}
