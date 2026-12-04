import Foundation
import SwiftData
import WidgetKit

/// App-level integration that projects feature data into the widget snapshot.
/// Lives in `App` because it spans Habits and Daily Tasks.
@MainActor
enum WidgetSync {
    private static var pendingTask: Task<Void, Never>?
    private static var lastSignature: String?

    /// Coalesces rapid `ModelContext.didSave` bursts (e.g. typing notes or batch edits)
    /// so `MainActor` doesn't fetch all Habits/Tasks and reload WidgetKit on every keystroke.
    static func scheduleRefresh(in context: ModelContext, delay: Duration = .milliseconds(750)) {
        pendingTask?.cancel()
        pendingTask = Task { @MainActor in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            refresh(in: context)
        }
    }

    static func flushPendingRefresh(in context: ModelContext) {
        guard pendingTask != nil else { return }
        pendingTask?.cancel()
        pendingTask = nil
        refresh(in: context)
    }

    static func refresh(in context: ModelContext) {
        pendingTask?.cancel()
        pendingTask = nil

        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let tasks = (try? context.fetch(FetchDescriptor<DailyTask>())) ?? []

        let habitProgress = habits.dailyProgress()
        let taskProgress = tasks.progress()

        let todayHabits = habits.filter { $0.existed() && $0.isScheduled() }
        let items = todayHabits.prefix(8).map {
            WidgetHabitItem(
                id: $0.id.uuidString,
                name: $0.name,
                icon: $0.icon,
                colorName: $0.colorName,
                isDone: $0.isCompleted()
            )
        }

        let dayKey = DayKey.today(calendar: .gregorian()).rawValue
        let itemSig = items.map { "\($0.id):\($0.name):\($0.icon):\($0.colorName):\($0.isDone)" }.joined(separator: "|")
        let signature = "\(dayKey)#\(habitProgress.done)/\(habitProgress.total)#\(taskProgress.done)/\(taskProgress.total)#\(itemSig)"

        guard signature != lastSignature else { return }
        lastSignature = signature

        WidgetSnapshot(
            updatedAt: .now,
            dayKey: dayKey,
            habitsDone: habitProgress.done,
            habitsTotal: habitProgress.total,
            tasksDone: taskProgress.done,
            tasksTotal: taskProgress.total,
            habits: Array(items)
        ).save()

        WidgetCenter.shared.reloadAllTimelines()
    }
}
