import Foundation

/// ملف مشترك بين التطبيق والـ Widget (فعّل Target Membership للاثنين).
enum SharedConfig {
    /// لازم يطابق اسم App Group الذي تفعّله في Xcode للتطبيق وللـ Widget.
    nonisolated static let appGroupID = "group.com.ahmedalwaseai.personalos"
    nonisolated static let snapshotKey = "widgetSnapshot.v1"
}

nonisolated struct WidgetHabitItem: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var icon: String
    var colorName: String
    var isDone: Bool
}

/// لقطة صغيرة عن اليوم يكتبها التطبيق ويقرؤها الـ Widget.
nonisolated struct WidgetSnapshot: Codable {
    var updatedAt: Date
    /// اليوم المنطقي الذي كُتبت فيه اللقطة. اختياري للتوافق مع اللقطات القديمة.
    var dayKey: String? = nil
    var habitsDone: Int
    var habitsTotal: Int
    var tasksDone: Int
    var tasksTotal: Int
    var habits: [WidgetHabitItem]

    var done: Int { habitsDone + tasksDone }
    var total: Int { habitsTotal + tasksTotal }
    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }

    /// اللقطة من اليوم الحالي؟ وإلا الأرقام قديمة.
    var isFromToday: Bool {
        let today = DayKey.today(calendar: .gregorian()).rawValue
        if let dayKey {
            return dayKey == today
        }
        return Calendar.gregorian().isDateInToday(updatedAt)
    }

    nonisolated static let empty = WidgetSnapshot(
        updatedAt: .distantPast, habitsDone: 0, habitsTotal: 0,
        tasksDone: 0, tasksTotal: 0, habits: []
    )

    nonisolated static let sample = WidgetSnapshot(
        updatedAt: .now, habitsDone: 2, habitsTotal: 4, tasksDone: 1, tasksTotal: 3,
        habits: [
            WidgetHabitItem(id: "1", name: "قراءة", icon: "book.fill", colorName: "blue", isDone: true),
            WidgetHabitItem(id: "2", name: "مشي", icon: "figure.walk", colorName: "green", isDone: true),
            WidgetHabitItem(id: "3", name: "ماء", icon: "drop.fill", colorName: "teal", isDone: false),
            WidgetHabitItem(id: "4", name: "برمجة", icon: "laptopcomputer", colorName: "indigo", isDone: false)
        ]
    )

    nonisolated static func load() -> WidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: SharedConfig.appGroupID),
              let data = defaults.data(forKey: SharedConfig.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    nonisolated func save() {
        guard let defaults = UserDefaults(suiteName: SharedConfig.appGroupID),
              let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: SharedConfig.snapshotKey)
    }
}
