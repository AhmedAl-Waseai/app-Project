import Foundation
import SwiftData

/// ينشئ المجموعات الافتراضية مرة واحدة فقط (حتى لو حذفتها لاحقاً لن ترجع)
enum GroupSeeder {
    private static let flagKey = "groupsSeeded"

    private static let defaults: [(name: String, icon: String, color: String)] = [
        ("صباحي", "sunrise.fill", "orange"),
        ("دراسي / عملي", "book.closed.fill", "indigo"),
        ("مسائي", "moon.stars.fill", "purple")
    ]

    static func seedIfNeeded(in context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: flagKey) else { return }

        let count = (try? context.fetchCount(FetchDescriptor<ItemGroup>())) ?? 0
        if count == 0 {
            for (index, item) in defaults.enumerated() {
                context.insert(ItemGroup(name: item.name, icon: item.icon, colorName: item.color, sortOrder: index))
            }
            try? context.save()
        }
        UserDefaults.standard.set(true, forKey: flagKey)
    }
}
