import Foundation
import SwiftData
import Testing
@testable import PersonalOS

struct WidgetSnapshotTests {

    @Test("ترميز وفك ترميز WidgetSnapshotV2 يحافظ على جميع الأقسام")
    func v2RoundTripEncodingDecoding() throws {
        let suiteName = "test.widget.v2.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let sample = WidgetSnapshotV2.sample
        sample.save(defaults: defaults)

        let loaded = WidgetSnapshotV2.load(defaults: defaults)
        #expect(loaded != nil)
        #expect(loaded?.dayKey == sample.dayKey)
        #expect(loaded?.today == sample.today)
        #expect(loaded?.tasks == sample.tasks)
        #expect(loaded?.goals == sample.goals)
        #expect(loaded?.adhkar == sample.adhkar)
        #expect(loaded?.reading == sample.reading)
    }

    @Test("توافق القراءة مع v1 دون تغيير مفتاحه")
    func v1CompatibilityAlongSideV2() throws {
        let suiteName = "test.widget.v1v2.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let v1Data = try JSONEncoder().encode(WidgetSnapshot.sample)
        defaults.set(v1Data, forKey: SharedConfig.snapshotKey)

        let v2Data = try JSONEncoder().encode(WidgetSnapshotV2.sample)
        defaults.set(v2Data, forKey: SharedConfigV2.snapshotKey)

        let decodedV1 = try JSONDecoder().decode(
            WidgetSnapshot.self,
            from: try #require(defaults.data(forKey: SharedConfig.snapshotKey))
        )
        let decodedV2 = WidgetSnapshotV2.load(defaults: defaults)

        #expect(decodedV1.habits.count == 4)
        #expect(decodedV1.done == 3)
        #expect(decodedV2?.tasks.topTasks.count == 3)
    }

    @Test("بناء المهام المتأخرة وأهم 4 مهام اليوم بترتيب الوقت والأولوية")
    func buildsTopFourTasksAndOverdueCount() {
        let now = Date.now
        let tasks: [WidgetSnapshotBuilder.TaskInput] = [
            .init(id: UUID(), title: "متأخرة 1", isDone: false, isDueToday: false, isOverdue: true, timeMinutes: nil, priorityRaw: 1, createdAt: now),
            .init(id: UUID(), title: "متأخرة 2", isDone: false, isDueToday: false, isOverdue: true, timeMinutes: nil, priorityRaw: 2, createdAt: now),
            .init(id: UUID(), title: "مكتملة", isDone: true, isDueToday: true, isOverdue: false, timeMinutes: 8 * 60, priorityRaw: 3, createdAt: now),
            .init(id: UUID(), title: "مساءً", isDone: false, isDueToday: true, isOverdue: false, timeMinutes: 18 * 60, priorityRaw: 1, createdAt: now),
            .init(id: UUID(), title: "صباحاً", isDone: false, isDueToday: true, isOverdue: false, timeMinutes: 9 * 60, priorityRaw: 1, createdAt: now),
            .init(id: UUID(), title: "بلا وقت عالية", isDone: false, isDueToday: true, isOverdue: false, timeMinutes: nil, priorityRaw: 3, createdAt: now),
            .init(id: UUID(), title: "بلا وقت عادية", isDone: false, isDueToday: true, isOverdue: false, timeMinutes: nil, priorityRaw: 1, createdAt: now)
        ]

        let output = WidgetSnapshotBuilder.build(
            dayKey: "2026-12-10",
            habits: [],
            tasks: tasks,
            goals: [],
            morningAdhkar: .init(doneItems: 0, totalItems: 10, reminderMinutes: 360, reminderEnabled: true),
            eveningAdhkar: .init(doneItems: 0, totalItems: 10, reminderMinutes: 1050, reminderEnabled: true),
            currentBook: nil,
            privacy: .init()
        )

        #expect(output.v2.tasks.overdueCount == 2)
        #expect(output.v2.tasks.pendingTodayCount == 4)
        #expect(output.v2.tasks.doneTodayCount == 1)
        #expect(output.v2.tasks.topTasks.count == 4)
        #expect(output.v2.tasks.topTasks.map(\.title) == ["صباحاً", "مساءً", "بلا وقت عالية", "بلا وقت عادية"])
    }

    @Test("بناء هدف بلا موعد وجلسة أذكار جزئية ولا كتاب حالي")
    func buildsUndatedGoalPartialAdhkarAndMissingBook() {
        let goal = WidgetSnapshotBuilder.GoalInput(
            id: UUID(),
            title: "تعلم اللغة",
            isActive: true,
            combinedFraction: 0.42,
            daysRemaining: nil,
            createdAt: .now
        )

        let output = WidgetSnapshotBuilder.build(
            dayKey: "2026-12-10",
            habits: [],
            tasks: [],
            goals: [goal],
            morningAdhkar: .init(doneItems: 5, totalItems: 10, reminderMinutes: 360, reminderEnabled: true),
            eveningAdhkar: .init(doneItems: 10, totalItems: 10, reminderMinutes: 1050, reminderEnabled: false),
            currentBook: nil,
            privacy: .init()
        )

        #expect(output.v2.goals.activeCount == 1)
        #expect(output.v2.goals.nearestGoal?.title == "تعلم اللغة")
        #expect(output.v2.goals.nearestGoal?.daysRemaining == nil)
        #expect(output.v2.goals.nearestGoal?.fraction == 0.42)

        #expect(output.v2.adhkar.morning.status == .inProgress)
        #expect(output.v2.adhkar.morning.fraction == 0.5)
        #expect(output.v2.adhkar.evening.status == .completed)
        #expect(output.v2.adhkar.evening.fraction == 1.0)

        #expect(output.v2.reading.currentBook == nil)
    }

    @Test("قيم صفرية بلا قسمة على صفر واحترام إعدادات الخصوصية")
    func zeroValuesDoNotDivideByZeroAndPrivacyIsRespected() {
        let recoveryHabit = WidgetSnapshotBuilder.HabitInput(
            id: UUID(),
            name: "عادة تعافٍ حساسة",
            icon: "shield.fill",
            colorName: "red",
            isCompletedToday: false,
            isScheduledToday: true,
            existedToday: true,
            isArchived: false,
            isRecovery: true
        )
        let normalHabit = WidgetSnapshotBuilder.HabitInput(
            id: UUID(),
            name: "قراءة",
            icon: "book.fill",
            colorName: "blue",
            isCompletedToday: true,
            isScheduledToday: true,
            existedToday: true,
            isArchived: false,
            isRecovery: false
        )

        let zeroBook = WidgetSnapshotBuilder.BookInput(
            id: UUID(),
            title: "كتاب تجريبي",
            currentPage: 0,
            totalPages: 0,
            dailyPageGoal: 0,
            pagesToday: 0
        )

        let output = WidgetSnapshotBuilder.build(
            dayKey: "2026-12-10",
            habits: [recoveryHabit, normalHabit],
            tasks: [],
            goals: [],
            morningAdhkar: .init(doneItems: 0, totalItems: 0, reminderMinutes: nil, reminderEnabled: false),
            eveningAdhkar: .init(doneItems: 0, totalItems: 0, reminderMinutes: nil, reminderEnabled: false),
            currentBook: zeroBook,
            privacy: .init(hideRecoveryInWidget: true, hideTitlesInWidget: true)
        )

        #expect(output.v2.today.habits.count == 1)
        #expect(output.v2.today.habits.first?.id == normalHabit.id.uuidString)
        #expect(output.v2.today.habits.first?.name == "")
        #expect(output.v2.hideTitlesInWidget == true)

        #expect(output.v2.adhkar.morning.fraction == 0)
        #expect(output.v2.adhkar.morning.status == .notStarted)
        #expect(output.v2.reading.currentBook?.title == "")
        #expect(output.v2.reading.currentBook?.bookFraction == 0)
        #expect(output.v2.reading.currentBook?.dailyFraction == 0)
    }

    // MARK: - W1 Notes & W2 Pure Logic Tests

    @Test("توافق قراءة WidgetSnapshotV2 مع اللقطات القديمة بدون حقل language ودعم الإنجليزية")
    func v2LanguageBackwardCompatibilityAndEnglishFlag() throws {
        let legacyJSON = """
        {
          "updatedAt": 0,
          "dayKey": "2026-12-10",
          "hideTitlesInWidget": false,
          "today": { "habitsDone": 1, "habitsTotal": 2, "tasksDone": 0, "tasksTotal": 1, "habits": [] },
          "tasks": { "topTasks": [], "overdueCount": 0, "pendingTodayCount": 1, "doneTodayCount": 0 },
          "goals": { "nearestGoal": null, "activeCount": 0 },
          "adhkar": {
            "morning": { "status": "not_started", "doneItems": 0, "totalItems": 11, "reminderMinutes": 360, "reminderEnabled": true },
            "evening": { "status": "not_started", "doneItems": 0, "totalItems": 12, "reminderMinutes": 1050, "reminderEnabled": true }
          },
          "reading": { "currentBook": null }
        }
        """
        let decodedLegacy = try JSONDecoder().decode(WidgetSnapshotV2.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.language == nil)
        #expect(decodedLegacy.isEnglish == false)

        let englishOutput = WidgetSnapshotBuilder.build(
            dayKey: "2026-12-10",
            language: "en",
            habits: [],
            tasks: [],
            goals: [],
            morningAdhkar: .init(doneItems: 0, totalItems: 11, reminderMinutes: 360, reminderEnabled: true),
            eveningAdhkar: .init(doneItems: 0, totalItems: 12, reminderMinutes: 1050, reminderEnabled: true),
            currentBook: nil,
            privacy: .init()
        )
        let encoded = try JSONEncoder().encode(englishOutput.v2)
        let decodedEnglish = try JSONDecoder().decode(WidgetSnapshotV2.self, from: encoded)
        #expect(decodedEnglish.language == "en")
        #expect(decodedEnglish.isEnglish == true)
    }

    @Test("مطابقة نسبة الهدف بين الودجت وشاشة التفاصيل لهدف له عادة مرتبطة")
    @MainActor
    func widgetGoalFractionMatchesDetailViewWithLinkedHabit() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext

        let goal = Goal(title: "الالتزام بالقراءة")
        let today = DayKey(year: 2026, month: 12, day: 10)
        let habit = Habit(name: "قراءة يومية", icon: "book.fill", colorName: "blue", createdAt: today.date())
        context.insert(goal)
        context.insert(habit)

        habit.toggle(on: today, in: context)
        try context.save()

        let extended = GoalExtendedData(linkedHabitIDs: [habit.id])

        // حساب شاشة تفاصيل الهدف (يمرر العادات المرتبطة)
        let detailFraction = GoalSmartEngine.combinedFraction(
            for: goal,
            tasks: [],
            links: [],
            habits: [habit],
            extended: extended,
            today: today
        )

        // التحقق أن تمرير habits: [] يختلف ويعطي 0
        let emptyHabitsFraction = GoalSmartEngine.combinedFraction(
            for: goal,
            tasks: [],
            links: [],
            habits: [],
            extended: extended,
            today: today
        )

        // حساب الودجت عبر WidgetSync + WidgetSnapshotBuilder
        let goalInputs = WidgetSync.makeGoalInputs(
            goals: [goal],
            tasks: [],
            links: [],
            habits: [habit],
            extendedByGoalID: [goal.id: extended],
            today: today
        )
        let output = WidgetSnapshotBuilder.build(
            dayKey: today.rawValue,
            habits: [],
            tasks: [],
            goals: goalInputs,
            morningAdhkar: .init(doneItems: 0, totalItems: 11, reminderMinutes: 360, reminderEnabled: true),
            eveningAdhkar: .init(doneItems: 0, totalItems: 12, reminderMinutes: 1050, reminderEnabled: true),
            currentBook: nil,
            privacy: .init()
        )

        let widgetFraction = try #require(output.v2.goals.nearestGoal?.fraction)
        #expect(detailFraction > 0)
        #expect(emptyHabitsFraction == 0)
        #expect(abs(widgetFraction - detailFraction) < 0.000_001)
    }

    @Test("AdhkarWidgetPeriodResolver يغطي جميع حالات التوقيت والاكتمال والإعدادات غير المعتادة")
    func adhkarPeriodResolverRules() {
        let cal = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)
        func date(hour: Int, minute: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: hour, minute: minute))!
        }

        let morningTime = 6 * 60       // 06:00
        let eveningTime = 17 * 60 + 30 // 17:30

        // 1. قبل الصباح
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 5, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .notStarted,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .morning, isUpcoming: true)
        )

        // 2. بين الوقتين (الصباح غير مكتمل)
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 11, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .inProgress,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .morning, isUpcoming: false)
        )

        // 2ب. بين الوقتين والصباح مكتمل -> الجلسة القادمة (المساء)
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 11, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .completed,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .evening, isUpcoming: true)
        )

        // 3. بعد المساء وكلاهما غير مكتمل -> أول جلسة غير مكتملة حان وقتها (الصباح)
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 20, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .notStarted,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .morning, isUpcoming: false)
        )

        // 4. صباح مكتمل / مساء غير مكتمل بعد وقت المساء -> المساء
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 20, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .completed,
                eveningStatus: .inProgress,
                calendar: cal
            ) == .session(period: .evening, isUpcoming: false)
        )

        // 5. كلاهما مكتمل -> أتممت أذكار اليوم
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 20, minute: 0),
                morningTime: morningTime,
                eveningTime: eveningTime,
                morningStatus: .completed,
                eveningStatus: .completed,
                calendar: cal
            ) == .allCompleted
        )

        // 6. وقت الصباح بعد وقت المساء (إعداد غريب: الصباح 19:00، المساء 07:00)
        let weirdMorning = 19 * 60
        let weirdEvening = 7 * 60
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 5, minute: 0),
                morningTime: weirdMorning,
                eveningTime: weirdEvening,
                morningStatus: .notStarted,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .evening, isUpcoming: true)
        )
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 10, minute: 0),
                morningTime: weirdMorning,
                eveningTime: weirdEvening,
                morningStatus: .notStarted,
                eveningStatus: .notStarted,
                calendar: cal
            ) == .session(period: .evening, isUpcoming: false)
        )
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 10, minute: 0),
                morningTime: weirdMorning,
                eveningTime: weirdEvening,
                morningStatus: .notStarted,
                eveningStatus: .completed,
                calendar: cal
            ) == .session(period: .morning, isUpcoming: true)
        )
        #expect(
            AdhkarWidgetPeriodResolver.resolve(
                now: date(hour: 20, minute: 0),
                morningTime: weirdMorning,
                eveningTime: weirdEvening,
                morningStatus: .inProgress,
                eveningStatus: .completed,
                calendar: cal
            ) == .session(period: .morning, isUpcoming: false)
        )
    }

    @Test("WidgetTimelineDates.boundaries يحسب منتصف الليل وحدود الأذكار القادمة وعبور اليوم والتوقيت الصيفي")
    func timelineBoundariesCalculation() {
        let utcCal = Calendar.gregorian(timeZone: TimeZone(secondsFromGMT: 0)!)
        let dec10_1000 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 10, minute: 0))!
        let dec10_1730 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 17, minute: 30))!
        let dec11_0000 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 0, minute: 0))!
        let dec11_0600 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 6, minute: 0))!
        let dec11_1730 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 17, minute: 30))!

        // 1. منتصف الليل التالي فقط للودجتات غير الأذكار
        let basic = WidgetTimelineDates.boundaries(now: dec10_1000, adhkarTimes: [], calendar: utcCal)
        #expect(basic == [dec11_0000])

        // 2. حدود الأذكار القادمة فقط خلال 24 ساعة (يتجاهل 06:00 الماضي و17:30 غداً > 24h)
        let adhkar = WidgetTimelineDates.boundaries(now: dec10_1000, adhkarTimes: [6 * 60, 17 * 60 + 30], calendar: utcCal)
        #expect(adhkar == [dec10_1730, dec11_0000, dec11_0600])

        // 3. عبور منتصف الليل (23:30)
        let dec10_2330 = utcCal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 23, minute: 30))!
        let crossing = WidgetTimelineDates.boundaries(now: dec10_2330, adhkarTimes: [6 * 60, 17 * 60 + 30], calendar: utcCal)
        #expect(crossing == [dec11_0000, dec11_0600, dec11_1730])

        // 4. تغيّر التوقيت الصيفي (يوم 23 ساعة في نيويورك: 2026-03-08)
        let nyTZ = TimeZone(identifier: "America/New_York")!
        let nyCal = Calendar.gregorian(timeZone: nyTZ)
        let springNow = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 1, minute: 0))!
        let springMidnight = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 0, minute: 0))!
        let springMorning = nyCal.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 6, minute: 0))!
        let springBoundaries = WidgetTimelineDates.boundaries(now: springNow, adhkarTimes: [6 * 60], calendar: nyCal)
        #expect(springBoundaries == [springMorning, springMidnight])
    }

    @Test("DeepLinkRouter parse(build(x)) == x لكل الوجهات")
    func deepLinkRoundTripForAllDestinations() {
        let destinations: [DeepLinkDestination] = [
            .home,
            .habit(UUID()),
            .task(UUID()),
            .goal(UUID()),
            .adhkar(.morning),
            .adhkar(.evening),
            .book(UUID())
        ]

        for destination in destinations {
            let built = DeepLinkRouter.url(for: destination)
            let parsed = DeepLinkRouter.parse(built)
            #expect(parsed == destination)
        }

        // التحقق من توافق WidgetDeepLinkBuilder المباشر مع DeepLinkRouter.parse
        let sampleID = UUID()
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .home)) == .home)
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .habit(sampleID.uuidString))) == .habit(sampleID))
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .task(sampleID.uuidString))) == .task(sampleID))
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .goal(sampleID.uuidString))) == .goal(sampleID))
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .adhkar(.morning))) == .adhkar(.morning))
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .adhkar(.evening))) == .adhkar(.evening))
        #expect(DeepLinkRouter.parse(WidgetDeepLinkBuilder.url(for: .book(sampleID.uuidString))) == .book(sampleID))
    }
}
