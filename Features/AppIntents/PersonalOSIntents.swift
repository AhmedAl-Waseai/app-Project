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
        // Keep the persistent container and ModelContext entirely on MainActor.
        // Neither SwiftData object crosses the actor boundary.
        let taskTitle = title
        let dialog = await MainActor.run { () -> String in
            let openResult = AppModelContainer.open()
            guard let container = openResult.container else {
                return "تعذّر فتح بيانات Personal OS. افتح التطبيق وتحقق من قاعدة البيانات ثم حاول مرة أخرى."
            }

            do {
                let context = ModelContext(container)
                let task = DailyTask(title: taskTitle)
                context.insert(task)
                try context.save()
                return "أضفت «\(taskTitle)» إلى مهام اليوم."
            } catch {
                return "تعذّرت إضافة المهمة: \(error.localizedDescription)"
            }
        }

        return .result(dialog: IntentDialog(stringLiteral: dialog))
    }
}

/// تعليم عادة كمنجزة اليوم عبر Siri.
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
        // Keep all SwiftData access on MainActor; return only a Sendable String.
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
                    habit.toggle(in: context)
                    try context.save()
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
    }
}
