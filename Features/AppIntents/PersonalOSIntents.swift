import AppIntents
import Foundation
import SwiftData

/// إضافة مهمة سريعة عبر Siri أو تطبيق الاختصارات.
struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "إضافة مهمة"
    static var description = IntentDescription("أضف مهمة إلى قائمة اليوم في Personal OS.")
    static var openAppWhenRun = false

    @Parameter(title: "عنوان المهمة")
    var title: String

    static var parameterSummary: some ParameterSummary {
        Summary("أضف مهمة \(\.$title)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let taskTitle = title
        let dialog = await MainActor.run { () -> String in
            let openResult = AppModelContainer.open()
            guard let container = openResult.container else {
                return "تعذّر فتح بيانات Personal OS. افتح التطبيق وتحقق من قاعدة البيانات ثم حاول مرة أخرى."
            }

            do {
                let context = ModelContext(container)
                _ = try Self.createTask(title: taskTitle, in: context)
                return "أضفت «\(taskTitle)» إلى مهام اليوم."
            } catch {
                return "تعذّرت إضافة المهمة: \(error.localizedDescription)"
            }
        }

        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }

    @MainActor
    @discardableResult
    static func createTask(title: String, in context: ModelContext) throws -> DailyTask {
        let task = DailyTask(title: title)
        context.insert(task)
        try context.save()
        WidgetSync.refresh(in: context)
        return task
    }
}

/// تعليم عادة كمنجزة اليوم عبر Siri عبر المحرك الموحد.
struct CompleteHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "إنجاز عادة"
    static var description = IntentDescription("علّم عادة كمنجزة اليوم في Personal OS.")
    static var openAppWhenRun = false

    @Parameter(title: "اسم العادة")
    var habitName: String

    static var parameterSummary: some ParameterSummary {
        Summary("أنجز عادة \(\.$habitName)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let requestedHabitName = habitName
        let dialog = await MainActor.run { () -> String in
            let openResult = AppModelContainer.open()
            guard let container = openResult.container else {
                return "تعذّر فتح بيانات Personal OS. افتح التطبيق وتحقق من قاعدة البيانات ثم حاول مرة أخرى."
            }

            do {
                let context = ModelContext(container)
                let habits = try context.fetch(FetchDescriptor<Habit>())
                let query = requestedHabitName.trimmingCharacters(in: .whitespacesAndNewlines)

                guard let habit = habits.first(where: {
                    $0.name.localizedStandardContains(query)
                }) else {
                    return "لم أجد عادة باسم «\(requestedHabitName)». جرّب اسماً أقرب."
                }

                if !habit.isCompleted() {
                    _ = ActivityProgressEngine.markHabitCompleted(habit, source: "siriIntent", in: context)
                    try context.save()
                    WidgetSync.refresh(in: context)
                    return "أنجزت «\(habit.name)». أحسنت!"
                }

                return "«\(habit.name)» منجزة مسبقاً اليوم."
            } catch {
                return "تعذّر تحديث العادة: \(error.localizedDescription)"
            }
        }

        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// إكمال مهمة يومية عبر Siri والاختصارات (المرحلة 10).
struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "إكمال مهمة"
    static var description = IntentDescription("علّم مهمة يومية كمكتملة عبر محرك النشاط الموحد.")
    static var openAppWhenRun = false

    @Parameter(title: "اسم المهمة")
    var taskTitle: String

    static var parameterSummary: some ParameterSummary {
        Summary("أكمل مهمة \(\.$taskTitle)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let queryTitle = taskTitle
        let dialog = await MainActor.run { () -> String in
            let openResult = AppModelContainer.open()
            guard let container = openResult.container else {
                return "تعذّر فتح بيانات Personal OS."
            }

            do {
                let context = ModelContext(container)
                let tasks = try context.fetch(FetchDescriptor<DailyTask>())
                let query = queryTitle.trimmingCharacters(in: .whitespacesAndNewlines)

                guard let task = tasks.first(where: { !$0.isDone && $0.title.localizedStandardContains(query) }) else {
                    return "لم أجد مهمة غير مكتملة باسم «\(queryTitle)»."
                }

                _ = ActivityProgressEngine.toggleTask(task, in: context)
                try context.save()
                WidgetSync.refresh(in: context)
                return "أكملت مهمة «\(task.title)»."
            } catch {
                return "تعذّر إكمال المهمة: \(error.localizedDescription)"
            }
        }
        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// تسجيل جلسة تركيز عبر Siri والاختصارات (المرحلة 10).
struct LogFocusSessionIntent: AppIntent {
    static var title: LocalizedStringResource = "تسجيل جلسة تركيز"
    static var description = IntentDescription("سجّل جلسة تركيز في مركز الرفاهية والتركيز.")
    static var openAppWhenRun = false

    @Parameter(title: "عنوان الجلسة", default: "جلسة تركيز")
    var sessionTitle: String

    @Parameter(title: "المدة بالدقائق", default: 25)
    var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("سجّل جلسة تركيز \(\.$sessionTitle) لمدة \(\.$minutes) دقيقة")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let titleCopy = sessionTitle
        let mins = max(1, minutes)
        let (record, _) = await MainActor.run {
            ActivityProgressEngine.recordFocusSession(
                title: titleCopy,
                durationMinutes: mins
            )
        }
        return .result(dialog: IntentDialog(stringLiteral: "تم تسجيل «\(record.title)» لمدة \(record.durationMinutes) دقيقة."))
    }
}

/// استعراض ملخص اليوم عبر Siri (المرحلة 10).
struct TodaySummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "ملخص اليوم"
    static var description = IntentDescription("اعرض ملخص العادات والمهام المنجزة اليوم.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let dialog = await MainActor.run { () -> String in
            let openResult = AppModelContainer.open()
            guard let container = openResult.container else {
                return "تعذّر فتح بيانات Personal OS."
            }
            let context = ModelContext(container)
            let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
            let tasks = (try? context.fetch(FetchDescriptor<DailyTask>())) ?? []
            let hProg = habits.dailyProgress()
            let tProg = tasks.progress()
            return "اليوم أنجزت \(tProg.done) من \(tProg.total) مهام، و\(hProg.done) من \(hProg.total) عادات."
        }
        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

struct PersonalOSShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "أضف مهمة في \(.applicationName)",
                "مهمة جديدة في \(.applicationName)"
            ],
            shortTitle: "مهمة جديدة",
            systemImageName: "checklist"
        )

        AppShortcut(
            intent: CompleteHabitIntent(),
            phrases: [
                "أنجز عادة في \(.applicationName)",
                "سجّل عادة في \(.applicationName)"
            ],
            shortTitle: "إنجاز عادة",
            systemImageName: "checkmark.circle"
        )

        AppShortcut(
            intent: CompleteTaskIntent(),
            phrases: [
                "أكمل مهمة في \(.applicationName)",
                "أنهِ مهمة في \(.applicationName)"
            ],
            shortTitle: "إكمال مهمة",
            systemImageName: "checkmark.square"
        )

        AppShortcut(
            intent: LogFocusSessionIntent(),
            phrases: [
                "سجّل جلسة تركيز في \(.applicationName)"
            ],
            shortTitle: "جلسة تركيز",
            systemImageName: "timer"
        )

        AppShortcut(
            intent: TodaySummaryIntent(),
            phrases: [
                "ملخص اليوم في \(.applicationName)"
            ],
            shortTitle: "ملخص اليوم",
            systemImageName: "chart.bar.fill"
        )
    }
}
