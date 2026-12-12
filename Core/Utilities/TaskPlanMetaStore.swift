import Foundation

/// تخزين خفيف للوقت الاختياري والمدة التقديرية للمهام دون تعديل مخطط قاعدة البيانات.
enum TaskPlanMetaStore {
    private static let keyPrefix = "task.planMeta."

    struct Meta: Codable, Equatable, Sendable {
        var reminderMinutes: Int?
        var estimatedMinutes: Int?
    }

    static func load(for taskID: UUID, defaults: UserDefaults = .standard) -> Meta {
        guard let data = defaults.data(forKey: keyPrefix + taskID.uuidString),
              let decoded = try? JSONDecoder().decode(Meta.self, from: data) else {
            return Meta()
        }
        return decoded
    }

    static func save(_ meta: Meta, for taskID: UUID, defaults: UserDefaults = .standard) {
        if meta.reminderMinutes == nil && meta.estimatedMinutes == nil {
            defaults.removeObject(forKey: keyPrefix + taskID.uuidString)
        } else if let data = try? JSONEncoder().encode(meta) {
            defaults.set(data, forKey: keyPrefix + taskID.uuidString)
        }
    }
}
