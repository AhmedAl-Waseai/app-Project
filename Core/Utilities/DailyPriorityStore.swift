import Foundation

/// علامة «من أولويات اليوم» لمهمة أو عادة.
///
/// تُخزَّن خارج مخطط SwiftData عمداً: المخطط الحالي مجمّد في نسخة صريحة،
/// وإضافة حقل جديد كانت ستفرض ترحيلاً كاملاً لكل المخازن. العلامة مرتبطة
/// بمعرّف العنصر وتبقى حتى يزيلها المستخدم من الواجهة.
enum DailyPriorityStore {
    static let storageKey = "dashboard.dailyPriorities.v1"

    struct Pins: Codable, Equatable, Sendable {
        var habitIDs: Set<UUID> = []
        var taskIDs: Set<UUID> = []

        var isEmpty: Bool { habitIDs.isEmpty && taskIDs.isEmpty }
    }

    static func decode(_ data: Data) -> Pins {
        guard !data.isEmpty,
              let pins = try? JSONDecoder().decode(Pins.self, from: data) else {
            return Pins()
        }
        return pins
    }

    static func encode(_ pins: Pins) -> Data {
        (try? JSONEncoder().encode(pins)) ?? Data()
    }

    static func isPinned(habitID: UUID, in data: Data) -> Bool {
        decode(data).habitIDs.contains(habitID)
    }

    static func isPinned(taskID: UUID, in data: Data) -> Bool {
        decode(data).taskIDs.contains(taskID)
    }

    static func setHabit(_ habitID: UUID, pinned: Bool, in data: inout Data) {
        var pins = decode(data)
        if pinned {
            pins.habitIDs.insert(habitID)
        } else {
            pins.habitIDs.remove(habitID)
        }
        data = encode(pins)
    }

    static func setTask(_ taskID: UUID, pinned: Bool, in data: inout Data) {
        var pins = decode(data)
        if pinned {
            pins.taskIDs.insert(taskID)
        } else {
            pins.taskIDs.remove(taskID)
        }
        data = encode(pins)
    }

    /// يزيل العلامات اليتيمة بعد حذف العناصر، حتى لا تتضخم القائمة.
    static func prune(habitIDs: Set<UUID>, taskIDs: Set<UUID>, in data: inout Data) {
        var pins = decode(data)
        let keptHabits = pins.habitIDs.intersection(habitIDs)
        let keptTasks = pins.taskIDs.intersection(taskIDs)
        guard keptHabits != pins.habitIDs || keptTasks != pins.taskIDs else { return }
        pins.habitIDs = keptHabits
        pins.taskIDs = keptTasks
        data = encode(pins)
    }
}
