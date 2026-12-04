import Foundation
import SwiftData

/// تقدّم عادة في يوم واحد: العدد (للعادات العددية) وملاحظة اليوم.
///
/// صف واحد لكل (عادة، يوم) تضمنه `HabitProgressService`. إنجاز اليوم نفسه
/// يبقى في `HabitLog`، وهذا الكيان فقط يحمل التفاصيل.
@Model
final class HabitProgressEntry {
    var id: UUID = UUID()
    var habitID: UUID = UUID()
    /// اليوم المنطقي بصيغة yyyy-MM-dd (انظر `DayKey`).
    var dayKey: String = ""
    var count: Int = 0
    var note: String = ""
    var updatedAt: Date = Date.now

    init(habitID: UUID, dayKey: String, count: Int = 0, note: String = "") {
        self.id = UUID()
        self.habitID = habitID
        self.dayKey = dayKey
        self.count = max(count, 0)
        self.note = note
        self.updatedAt = .now
    }
}
