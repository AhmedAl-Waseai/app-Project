import Foundation
import SwiftData

@Model
final class DailyTask {
    var id: UUID = UUID()
    var title: String = ""

    /// اليوم المخصص للمهمة (بداية اليوم)
    var day: Date = Date.now

    var isDone: Bool = false
    var completedAt: Date? = nil
    var groupID: UUID? = nil
    var createdAt: Date = Date.now

    init(title: String, day: Date = .now, groupID: UUID? = nil) {
        self.title = title
        self.day = Calendar.current.startOfDay(for: day)
        self.groupID = groupID
    }
}
