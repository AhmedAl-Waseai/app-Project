import SwiftUI

/// هوية بصرية خفيفة للمهمة: أيقونة + لون، تُشتق من المجموعة أو من كلمات
/// العنوان، ويمكن للمستخدم تثبيت أيقونة صريحة من نموذج المهمة.
struct TaskVisual: Equatable {
    let symbol: String
    let tint: Color
}

/// مكتبة أيقونات المهام المقترحة، مع كلمات مفتاحية عربية وإنجليزية
/// لاقتراح الأيقونة المناسبة تلقائياً من عنوان المهمة.
enum TaskIconLibrary {
    struct Option: Identifiable, Equatable {
        let symbol: String
        let title: String
        let keywords: [String]
        let palette: AppPalette

        var id: String { symbol }
        var tint: Color { palette.color }
    }

    static let options: [Option] = [
        Option(
            symbol: "book.fill",
            title: "قراءة",
            keywords: ["قرا", "كتاب", "دراس", "مذاكر", "مراجع", "read", "book", "study", "review"],
            palette: .indigo
        ),
        Option(
            symbol: "figure.run",
            title: "رياضة",
            keywords: ["رياض", "مشي", "جري", "تمرين", "نادي", "مشي", "gym", "walk", "run", "workout"],
            palette: .green
        ),
        Option(
            symbol: "dumbbell.fill",
            title: "أثقال",
            keywords: ["حديد", "أثقال", "اثقال", "قوة", "dumbbell", "weights", "lift"],
            palette: .orange
        ),
        Option(
            symbol: "moon.stars.fill",
            title: "نوم",
            keywords: ["نوم", "نام", "صلا", "صوم", "sleep", "pray", "fast"],
            palette: .purple
        ),
        Option(
            symbol: "phone.fill",
            title: "اتصال",
            keywords: ["اتصل", "هاتف", "مكالم", "اتصال", "call", "phone"],
            palette: .green
        ),
        Option(
            symbol: "cart.fill",
            title: "تسوق",
            keywords: ["تسوق", "شرا", "سوق", "بقال", "buy", "shop", "grocery", "market"],
            palette: .blue
        ),
        Option(
            symbol: "briefcase.fill",
            title: "عمل",
            keywords: ["عمل", "شغل", "اجتماع", "مكتب", "بريد", "work", "meeting", "office", "email", "job"],
            palette: .orange
        ),
        Option(
            symbol: "cross.case.fill",
            title: "صحة",
            keywords: ["صح", "دواء", "طبيب", "صيد", "عياد", "doctor", "medicine", "health", "clinic", "pill"],
            palette: .red
        ),
        Option(
            symbol: "creditcard.fill",
            title: "مال",
            keywords: ["فاتور", "ميزاني", "فلوس", "دفع", "bill", "budget", "pay", "bank", "invoice"],
            palette: .orange
        ),
        Option(
            symbol: "fork.knife",
            title: "طعام",
            keywords: ["طعام", "طبخ", "غداء", "عشاء", "فطور", "قهوة", "cook", "meal", "food", "lunch", "dinner", "coffee"],
            palette: .orange
        ),
        Option(
            symbol: "house.fill",
            title: "منزل",
            keywords: ["منزل", "بيت", "تنظيف", "غسيل", "ترتيب", "home", "clean", "laundry", "house"],
            palette: .teal
        ),
        Option(
            symbol: "airplane",
            title: "سفر",
            keywords: ["سفر", "مطار", "طيران", "رحلة", "travel", "flight", "airport", "trip"],
            palette: .teal
        ),
        Option(
            symbol: "car.fill",
            title: "سيارة",
            keywords: ["سيارة", "مواصلات", "بنزين", "car", "drive", "fuel", "transport"],
            palette: .blue
        ),
        Option(
            symbol: "paintbrush.fill",
            title: "إبداع",
            keywords: ["تصميم", "رسم", "إبداع", "ابداع", "كتابة", "design", "draw", "create", "write"],
            palette: .pink
        ),
        Option(
            symbol: "envelope.fill",
            title: "رسائل",
            keywords: ["رسال", "بريد", "تواصل", "email", "message", "mail", "reply"],
            palette: .indigo
        ),
        Option(
            symbol: "heart.fill",
            title: "عائلة",
            keywords: ["عائل", "أهل", "اهل", "زيارة", "هدية", "family", "visit", "gift"],
            palette: .pink
        ),
        Option(
            symbol: "star.fill",
            title: "عام",
            keywords: [],
            palette: .teal
        )
    ]

    static func option(for symbol: String) -> Option? {
        options.first { $0.symbol == symbol }
    }

    /// اقتراح أيقونة من نص العنوان؛ يعيد أول تطابق بحسب ترتيب المكتبة.
    static func suggestion(for title: String) -> Option? {
        let normalized = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalized.isEmpty else { return nil }

        return options.first { option in
            option.keywords.contains { keyword in
                normalized.contains(keyword.lowercased())
            }
        }
    }
}

/// تخزين أيقونة المهمة في UserDefaults بجانب المخطط المجمّد، مثل تخزين
/// أولويات اليوم، حتى لا نغيّر مخطط SwiftData.
enum TaskIconStore {
    static let storageKey = "tasks.icons.v1"

    static func decode(_ data: Data) -> [UUID: String] {
        guard !data.isEmpty,
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }

        var result: [UUID: String] = [:]
        for (key, value) in raw {
            guard let id = UUID(uuidString: key), !value.isEmpty else { continue }
            result[id] = value
        }
        return result
    }

    static func encode(_ map: [UUID: String]) -> Data {
        let raw = Dictionary(uniqueKeysWithValues: map.map { ($0.key.uuidString, $0.value) })
        return (try? JSONEncoder().encode(raw)) ?? Data()
    }

    static func icon(for taskID: UUID, in data: Data) -> String? {
        decode(data)[taskID]
    }

    static func setIcon(_ symbol: String?, for taskID: UUID, in data: inout Data) {
        var map = decode(data)
        if let symbol, !symbol.isEmpty {
            map[taskID] = symbol
        } else {
            map.removeValue(forKey: taskID)
        }
        data = encode(map)
    }
}

enum TaskVisualResolver {
    /// الأولوية: أيقونة صريحة من المستخدم، ثم أيقونة المجموعة، ثم اقتراح
    /// من العنوان، ثم أيقونة عامة.
    static func visual(
        for task: DailyTask,
        groups: [ItemGroup] = [],
        overrides: [UUID: String] = [:]
    ) -> TaskVisual {
        if let symbol = overrides[task.id] {
            if let option = TaskIconLibrary.option(for: symbol) {
                return TaskVisual(symbol: option.symbol, tint: option.tint)
            }
            return TaskVisual(symbol: symbol, tint: AppColors.brightTeal)
        }

        if let group = task.groupID.flatMap({ id in groups.first { $0.id == id } }) {
            return TaskVisual(symbol: group.icon, tint: group.color)
        }

        if let option = TaskIconLibrary.suggestion(for: task.title) {
            return TaskVisual(symbol: option.symbol, tint: option.tint)
        }

        return TaskVisual(symbol: "checklist", tint: AppColors.brightTeal)
    }
}

/// فقاعة أيقونة المهمة: دائرة ملوّنة في Classic، وأيقونة زجاجية `GlassIcon` في Frost وAurora.
struct TaskIconBubble: View {
    let visual: TaskVisual
    var size: CGFloat = 40
    var isDone: Bool = false

    @Environment(AppTheme.self) private var theme

    var body: some View {
        if theme.visualTheme != .classic && !isDone {
            GlassIcon(symbol: visual.symbol, tint: visual.tint, size: size)
        } else {
            Image(systemName: visual.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(isDone ? AppColors.secondaryText : visual.tint)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(visual.tint.opacity(isDone ? 0.06 : 0.14))
                )
                .overlay {
                    Circle()
                        .strokeBorder(
                            visual.tint.opacity(isDone ? 0.10 : 0.24),
                            lineWidth: 1
                        )
                }
                .accessibilityHidden(true)
        }
    }
}
