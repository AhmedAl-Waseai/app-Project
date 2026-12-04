import Foundation
import SwiftData

/// نوع العادة في التتبع اليومي.
enum HabitKind: Int, CaseIterable, Identifiable, Codable, Sendable {
    case done = 0
    case counted = 1
    case duration = 2
    case negative = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .done: "نعم / لا"
        case .counted: "بعدد"
        case .duration: "بمدة"
        case .negative: "تجنب عادة"
        }
    }

    var systemImage: String {
        switch self {
        case .done: "checkmark.circle"
        case .counted: "number.circle"
        case .duration: "timer"
        case .negative: "hand.raised.circle"
        }
    }

    var defaultUnit: String {
        switch self {
        case .duration: "دقيقة"
        default: ""
        }
    }
}

/// إعداد إضافي لعادة (نوعها وهدفها العددي أو الزمني).
///
/// كيان مستقل يرتبط بالعادة بالمعرّف (مثل `GoalTaskLink`) حتى لا يتغيّر شكل
/// `Habit` ولا يحتاج المخطط إلى تجميد نسخة قديمة منه. غياب الإعداد يعني أن
/// العادة «نعم/لا» كما كانت دائماً.
@Model
final class HabitConfig {
    /// نوع العادة: 0 = نعم/لا، 1 = بعدد، 2 = بمدة، 3 = تجنب عادة.
    nonisolated static let kindDone = 0
    nonisolated static let kindCounted = 1
    nonisolated static let kindDuration = 2
    nonisolated static let kindNegative = 3

    var id: UUID = UUID()
    var habitID: UUID = UUID()
    var kindRaw: Int = 0
    /// الهدف اليومي للعادة العددية أو الزمنية (8 أكواب، 20 دقيقة...). الحد الأدنى 1.
    var targetCount: Int = 1
    /// وحدة العدّ للعرض (كوب، صفحة، دقيقة). اختيارية.
    var unit: String = ""
    var createdAt: Date = Date.now

    init(habitID: UUID, kindRaw: Int = 0, targetCount: Int = 1, unit: String = "") {
        self.id = UUID()
        self.habitID = habitID
        self.kindRaw = kindRaw
        self.targetCount = max(targetCount, 1)
        self.unit = unit
        self.createdAt = .now
    }

    var kind: HabitKind {
        HabitKind(rawValue: kindRaw) ?? .done
    }

    /// العادات التي تعتمد على عداد أو مدة تستخدم `HabitProgressEntry.count`.
    var isCounted: Bool {
        kindRaw == HabitConfig.kindCounted || kindRaw == HabitConfig.kindDuration
    }

    var isDuration: Bool { kindRaw == HabitConfig.kindDuration }
    var isNegative: Bool { kindRaw == HabitConfig.kindNegative }
}

/// بيانات إدارة العادة الإضافية (الأرشفة، الهدف الأسبوعي المرن، أيام الراحة المخططة).
/// محفوظة خارج SwiftData للحفاظ على توافق `AppSchemaV4`.
struct HabitExtendedMeta: Codable, Equatable, Sendable {
    var isArchived: Bool = false
    var archivedAt: Date? = nil
    /// هدف أسبوعي مرن (مثلاً 3 مرات في الأسبوع بغض النظر عن الأيام المحددة).
    var weeklyTarget: Int? = nil
    /// أيام الراحة المخططة (1..7) التي لا تُحتسب كأيام فائتة.
    var plannedRestWeekdays: [Int] = []
}

enum HabitManagementPersistence {
    private static let storageKey = "phase04.habit.meta.v1"

    static func loadAll(defaults: UserDefaults = .standard) -> [String: HabitExtendedMeta] {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: HabitExtendedMeta].self, from: data) else {
            return [:]
        }
        return decoded
    }

    static func saveAll(_ dict: [String: HabitExtendedMeta], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(dict) else { return }
        defaults.set(data, forKey: storageKey)
    }

    static func meta(for habitID: UUID, defaults: UserDefaults = .standard) -> HabitExtendedMeta {
        loadAll(defaults: defaults)[habitID.uuidString] ?? HabitExtendedMeta()
    }

    static func update(
        for habitID: UUID,
        defaults: UserDefaults = .standard,
        transform: (inout HabitExtendedMeta) -> Void
    ) {
        var all = loadAll(defaults: defaults)
        var current = all[habitID.uuidString] ?? HabitExtendedMeta()
        transform(&current)
        if current == HabitExtendedMeta() {
            all.removeValue(forKey: habitID.uuidString)
        } else {
            all[habitID.uuidString] = current
        }
        saveAll(all, defaults: defaults)
    }

    static func isArchived(_ habitID: UUID, defaults: UserDefaults = .standard) -> Bool {
        meta(for: habitID, defaults: defaults).isArchived
    }

    static func setArchived(_ archived: Bool, for habitID: UUID, defaults: UserDefaults = .standard) {
        update(for: habitID, defaults: defaults) { meta in
            meta.isArchived = archived
            meta.archivedAt = archived ? .now : nil
        }
    }

    static func weeklyTarget(for habitID: UUID, defaults: UserDefaults = .standard) -> Int? {
        guard let target = meta(for: habitID, defaults: defaults).weeklyTarget, target > 0 else { return nil }
        return min(target, 7)
    }

    static func setWeeklyTarget(_ target: Int?, for habitID: UUID, defaults: UserDefaults = .standard) {
        update(for: habitID, defaults: defaults) { meta in
            if let target, target > 0 {
                meta.weeklyTarget = min(max(target, 1), 7)
            } else {
                meta.weeklyTarget = nil
            }
        }
    }

    static func plannedRestWeekdays(for habitID: UUID, defaults: UserDefaults = .standard) -> [Int] {
        meta(for: habitID, defaults: defaults).plannedRestWeekdays
    }

    static func setPlannedRestWeekdays(_ weekdays: [Int], for habitID: UUID, defaults: UserDefaults = .standard) {
        let valid = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
        update(for: habitID, defaults: defaults) { meta in
            meta.plannedRestWeekdays = valid
        }
    }

    static func deleteMeta(for habitID: UUID, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        all.removeValue(forKey: habitID.uuidString)
        saveAll(all, defaults: defaults)
    }
}
