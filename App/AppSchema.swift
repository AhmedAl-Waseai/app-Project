import SwiftData

/// المكان الوحيد الذي تسجّل فيه نماذج SwiftData.
/// وحدة جديدة؟ أضف نماذجها هنا فقط.
enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Habit.self
    ]
}
