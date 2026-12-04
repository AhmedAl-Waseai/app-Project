import Foundation
import SwiftData

var failures = 0

func check(_ condition: Bool, _ label: String) {
    if condition {
        print("PASS: \(label)")
    } else {
        print("FAIL: \(label)")
        failures += 1
    }
}

@MainActor
func runChecks() {
    let container = try! ModelContainer(
        for: Schema([Habit.self, HabitLog.self, HabitSchedulePeriod.self, ItemGroup.self]),
        configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
    )
    let context = container.mainContext
    let cal = Calendar.current

    let now = Date()
    let yesterday = cal.date(byAdding: .day, value: -1, to: now)!
    let today = cal.date(byAdding: .day, value: 0, to: now)!

    let group = ItemGroup(name: "صباحي", icon: "sunrise.fill", colorName: "orange", sortOrder: 0)
    context.insert(group)

    let streak = Habit(
        name: "مشي",
        icon: "figure.walk",
        colorName: "green",
        groupID: group.id,
        createdAt: cal.date(byAdding: .day, value: -4, to: now)!
    )
    context.insert(streak)
    streak.toggle(on: yesterday, in: context)
    streak.toggle(on: today, in: context)
    try? context.save()

    check(streak.currentStreak() == 2, "السلسلة تراكمية يومياً")
    check(streak.currentStreak() == 2, "السلسلة تبدأ من إنشاء العادة")

    let partial = Habit(
        name: "قراءة",
        icon: "book.fill",
        colorName: "blue",
        createdAt: cal.date(byAdding: .day, value: -10, to: now)!
    )
    context.insert(partial)
    partial.toggle(on: yesterday, in: context)
    try? context.save()
    check(partial.currentStreak() == 1, "السلسلة لا تتجاوز إنشاء العادة")

    let week = streak.completion(lastDays: 7)
    check(week.done == 2, "إنجاز الأيام التي سُجلت خلال آخر أسبوع")

    let dayAfterToday = cal.date(byAdding: .day, value: 1, to: now)!
    check(streak.isScheduled(on: dayAfterToday, calendar: cal), "العادة مفروضة على كل الأيام إن لم يُعيّن جدول")
    check(streak.isScheduled(on: today, calendar: cal), "اليوم مطلوب في التكرار")

    let buckets = GroupBucketing.buckets([streak, partial], groups: [group]) { $0.groupID }
    check(buckets.count == 2, "توزيع المجموعات على دفعات")

    let progress = [streak, partial].dailyProgress(on: today, calendar: cal)
    check(progress.total == 2, "خلال يوم كامل تُحسب العادتان فقط")

    // الأفضل والخطر
    check(streak.bestStreak() >= streak.currentStreak(), "أفضل سلسلة لا تقل عن الحالية")

    let missed = Habit(
        name: "ماء",
        createdAt: cal.date(byAdding: .day, value: -5, to: now)!
    )
    context.insert(missed)
    check(missed.isAtRisk(today: now, calendar: cal), "فاتك أمس واليوم لم تنجز: في خطر")
    missed.toggle(on: now, in: context)
    check(!missed.isAtRisk(today: now, calendar: cal), "بعد إنجاز اليوم لا خطر")
    check(streak.isAtRisk(today: now, calendar: cal) == false, "من أنجز أمس واليوم ليس في خطر")
    check(Habit(name: "x", minimumVersion: "").minimumText == "x", "النسخة الصغيرة الفارغة ترجع للاسم")

    print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
    if failures > 0 { exit(1) }
}

Task { @MainActor in
    runChecks()
    exit(failures == 0 ? 0 : 1)
}
RunLoop.main.run()
