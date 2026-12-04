import SwiftUI

/// الألوان صارت مشتركة في Core، وهذا اسم بديل حتى يبقى الكود القديم شغالاً
typealias HabitColor = AppPalette

/// أيقونة واحدة في مكتبة العادات، مع كلمات مفتاحية عربية وإنجليزية
/// تساعد على اقتراح الأيقونة المناسبة تلقائياً أثناء كتابة اسم العادة.
struct HabitIconOption: Identifiable, Hashable {
    let symbol: String
    let title: String
    let colorName: String
    let keywords: [String]

    var id: String { symbol }

    var color: Color {
        AppPalette(rawValue: colorName)?.color ?? AppColors.accent
    }
}

enum HabitIcons {
    static let catalog: [HabitIconOption] = [
        .init(symbol: "star.fill", title: "نجمة", colorName: "indigo",
              keywords: ["نجم", "مميز", "أساسي", "star"]),
        .init(symbol: "checkmark.seal.fill", title: "إنجاز", colorName: "green",
              keywords: ["إنجاز", "نجاح", "هدف", "achievement", "success"]),
        .init(symbol: "target", title: "هدف", colorName: "red",
              keywords: ["هدف", "غاية", "تركيز", "target", "goal"]),

        .init(symbol: "figure.walk", title: "مشي", colorName: "green",
              keywords: ["مشي", "سير", "خطوات", "walk", "steps"]),
        .init(symbol: "figure.run", title: "جري", colorName: "orange",
              keywords: ["جري", "ركض", "كارديو", "run", "running", "cardio"]),
        .init(symbol: "figure.strengthtraining.traditional", title: "تمرين", colorName: "red",
              keywords: ["تمرين", "تمارين", "رياضة", "حديد", "جيم", "قوة", "gym", "workout"]),
        .init(symbol: "figure.mind.and.body", title: "يوغا", colorName: "teal",
              keywords: ["يوغا", "يوجا", "تأمل", "استرخاء", "تنفس", "yoga", "meditation", "breath"]),
        .init(symbol: "dumbbell.fill", title: "أثقال", colorName: "indigo",
              keywords: ["أثقال", "دمبل", "حديد", "dumbbell", "weights"]),
        .init(symbol: "figure.cooldown", title: "إطالة", colorName: "teal",
              keywords: ["إطالة", "تمدد", "تسخين", "stretch", "cooldown"]),

        .init(symbol: "heart.fill", title: "صحة", colorName: "red",
              keywords: ["صحة", "قلب", "عافية", "health", "heart"]),
        .init(symbol: "cross.case.fill", title: "علاج", colorName: "teal",
              keywords: ["علاج", "عيادة", "طبيب", "medical", "doctor", "therapy"]),
        .init(symbol: "pills.fill", title: "دواء", colorName: "orange",
              keywords: ["دواء", "حبوب", "فيتامين", "medicine", "pill", "vitamin"]),
        .init(symbol: "eye.fill", title: "نظر", colorName: "teal",
              keywords: ["نظر", "عيون", "بصر", "eyes", "vision"]),

        .init(symbol: "drop.fill", title: "ماء", colorName: "blue",
              keywords: ["ماء", "مياه", "شرب", "ترطيب", "water", "hydrate"]),
        .init(symbol: "waterbottle.fill", title: "قارورة", colorName: "teal",
              keywords: ["ماء", "قارورة", "شرب", "bottle", "water"]),
        .init(symbol: "cup.and.saucer.fill", title: "قهوة", colorName: "orange",
              keywords: ["قهوة", "كافيين", "coffee", "espresso"]),
        .init(symbol: "mug.fill", title: "شاي", colorName: "orange",
              keywords: ["شاي", "أعشاب", "tea", "herbal"]),

        .init(symbol: "fork.knife", title: "طعام", colorName: "green",
              keywords: ["أكل", "طعام", "وجبة", "طبخ", "food", "meal", "eat", "cook"]),
        .init(symbol: "carrot.fill", title: "صحي", colorName: "orange",
              keywords: ["خضار", "صحي", "سلطة", "دايت", "vegetable", "salad", "diet"]),

        .init(symbol: "bed.double.fill", title: "نوم", colorName: "indigo",
              keywords: ["نوم", "نوم مبكر", "سرير", "راحة", "sleep", "bed"]),
        .init(symbol: "moon.fill", title: "ليل", colorName: "purple",
              keywords: ["نوم", "ليل", "مساء", "sleep", "night"]),
        .init(symbol: "sun.max.fill", title: "صباح", colorName: "orange",
              keywords: ["صباح", "شمس", "روتين صباحي", "morning", "sun"]),
        .init(symbol: "sunrise.fill", title: "استيقاظ", colorName: "orange",
              keywords: ["استيقاظ", "صحو", "فجر", "wake", "morning"]),

        .init(symbol: "book.fill", title: "قراءة", colorName: "blue",
              keywords: ["قراءة", "كتاب", "قرآن", "مطالعة", "read", "book", "quran"]),
        .init(symbol: "book.closed.fill", title: "دراسة", colorName: "indigo",
              keywords: ["دراسة", "مراجعة", "مذاكرة", "study", "review"]),
        .init(symbol: "graduationcap.fill", title: "تعلّم", colorName: "blue",
              keywords: ["تعلم", "دورة", "جامعة", "مدرسة", "learn", "course", "school"]),
        .init(symbol: "pencil", title: "كتابة", colorName: "purple",
              keywords: ["كتابة", "تدوين", "مذكرة", "journal", "write"]),
        .init(symbol: "square.and.pencil", title: "ملاحظات", colorName: "teal",
              keywords: ["ملاحظات", "تدوين", "أفكار", "notes", "ideas"]),
        .init(symbol: "brain.head.profile", title: "تركيز", colorName: "purple",
              keywords: ["تركيز", "تفكير", "عقل", "ذهن", "focus", "brain"]),

        .init(symbol: "laptopcomputer", title: "عمل", colorName: "indigo",
              keywords: ["عمل", "كمبيوتر", "شغل", "برمجة", "work", "computer", "code"]),
        .init(symbol: "briefcase.fill", title: "مكتب", colorName: "indigo",
              keywords: ["عمل", "مكتب", "اجتماع", "work", "office", "meeting"]),
        .init(symbol: "envelope.fill", title: "بريد", colorName: "blue",
              keywords: ["بريد", "إيميل", "رسائل", "email", "mail"]),
        .init(symbol: "phone.fill", title: "تواصل", colorName: "green",
              keywords: ["اتصال", "مكالمة", "تواصل", "call", "phone"]),
        .init(symbol: "person.2.fill", title: "عائلة", colorName: "orange",
              keywords: ["عائلة", "أصدقاء", "اجتماعي", "family", "friends", "social"]),
        .init(symbol: "bubble.left.fill", title: "محادثة", colorName: "teal",
              keywords: ["محادثة", "كلام", "تواصل", "talk", "chat"]),

        .init(symbol: "hands.and.sparkles.fill", title: "صلاة", colorName: "green",
              keywords: ["صلاة", "مسجد", "فرض", "فجر", "prayer", "mosque"]),
        .init(symbol: "sparkles", title: "ذكر", colorName: "purple",
              keywords: ["ذكر", "استغفار", "دعاء", "تسبيح", "dhikr", "dua"]),
        .init(symbol: "heart.text.square.fill", title: "امتنان", colorName: "pink",
              keywords: ["امتنان", "شكر", "سعادة", "gratitude", "thankful"]),

        .init(symbol: "music.note", title: "موسيقى", colorName: "pink",
              keywords: ["موسيقى", "عزف", "بيانو", "music", "piano"]),
        .init(symbol: "headphones", title: "استماع", colorName: "indigo",
              keywords: ["بودكاست", "استماع", "صوت", "podcast", "listen"]),
        .init(symbol: "camera.fill", title: "تصوير", colorName: "teal",
              keywords: ["تصوير", "صورة", "كاميرا", "photo", "camera"]),
        .init(symbol: "paintbrush.fill", title: "رسم", colorName: "pink",
              keywords: ["رسم", "فن", "تلوين", "art", "draw", "paint"]),
        .init(symbol: "gamecontroller.fill", title: "ترفيه", colorName: "purple",
              keywords: ["لعب", "ألعاب", "ترفيه", "game", "play"]),

        .init(symbol: "leaf.fill", title: "طبيعة", colorName: "green",
              keywords: ["طبيعة", "هواء", "نبات", "nature", "plant"]),
        .init(symbol: "pawprint.fill", title: "حيوان", colorName: "orange",
              keywords: ["حيوان", "قطة", "كلب", "pet", "cat", "dog"]),
        .init(symbol: "cart.fill", title: "تسوق", colorName: "orange",
              keywords: ["تسوق", "شراء", "سوق", "shopping", "buy"]),
        .init(symbol: "banknote.fill", title: "مالية", colorName: "green",
              keywords: ["مال", "ميزانية", "توفير", "money", "budget", "save"]),
        .init(symbol: "house.fill", title: "منزل", colorName: "indigo",
              keywords: ["منزل", "تنظيف", "ترتيب", "home", "clean", "chores"]),
        .init(symbol: "wand.and.stars", title: "نظافة", colorName: "teal",
              keywords: ["تنظيف", "ترتيب", "نظافة", "استحمام", "clean", "tidy"]),
        .init(symbol: "airplane", title: "سفر", colorName: "blue",
              keywords: ["سفر", "رحلة", "travel", "trip", "flight"]),
        .init(symbol: "map.fill", title: "استكشاف", colorName: "green",
              keywords: ["استكشاف", "خريطة", "explore", "map"]),
    ]

    /// قائمة الأيقونات التقليدية المستخدمة في بقية الواجهات.
    static let all: [String] = catalog.map(\.symbol)

    static func option(for symbol: String) -> HabitIconOption? {
        catalog.first { $0.symbol == symbol }
    }

    static func title(for symbol: String) -> String {
        option(for: symbol)?.title ?? "أيقونة"
    }

    /// اقتراحات مرتبة حسب صلة الاسم. لو لم نجد تطابقاً نعرض اقتراحات عامة.
    static func suggestions(for name: String, limit: Int = 6) -> [HabitIconOption] {
        let ranked = rankedSuggestions(for: name)
        var result = Array(ranked.prefix(limit))

        if result.count < limit {
            for option in catalog where !result.contains(option) {
                result.append(option)
                if result.count == limit { break }
            }
        }
        return result
    }

    /// أفضل تطابق حقيقي فقط، بلا اقتراحات عامة.
    static func bestMatch(for name: String) -> HabitIconOption? {
        rankedSuggestions(for: name).first
    }

    private static let indexedCatalog: [(option: HabitIconOption, normalizedTitle: String, normalizedKeywords: [String])] = {
        catalog.map { option in
            (
                option: option,
                normalizedTitle: normalize(option.title),
                normalizedKeywords: option.keywords.map { normalize($0) }.filter { $0.count >= 2 }
            )
        }
    }()

    private static func rankedSuggestions(for name: String) -> [HabitIconOption] {
        let query = normalize(name)
        guard query.count >= 2 else { return [] }

        let scored: [(option: HabitIconOption, score: Int)] = indexedCatalog.compactMap { entry in
            var best = 0

            for key in entry.normalizedKeywords {
                if query.contains(key) {
                    best = max(best, key.count * 2 + 4)
                } else if key.contains(query), query.count >= 3 {
                    best = max(best, query.count)
                }
            }

            if entry.normalizedTitle.contains(query) {
                best = max(best, entry.normalizedTitle.count * 2)
            }

            return best > 0 ? (entry.option, best) : nil
        }

        return scored
            .sorted { $0.score > $1.score }
            .map(\.option)
    }

    /// تبسيط النص العربي: إزالة التشكيل وتوحيد الهمزات والتاء المربوطة والياء.
    private static func normalize(_ text: String) -> String {
        let folded = text.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "ar")
        )

        var result = ""
        result.reserveCapacity(folded.count)
        var lastWasSpace = true
        for ch in folded {
            switch ch {
            case "أ", "إ", "آ":
                result.append("ا")
                lastWasSpace = false
            case "ى", "ئ":
                result.append("ي")
                lastWasSpace = false
            case "ة":
                result.append("ه")
                lastWasSpace = false
            case "ؤ":
                result.append("و")
                lastWasSpace = false
            case "ـ":
                continue
            default:
                if ch.isWhitespace {
                    if !lastWasSpace {
                        result.append(" ")
                        lastWasSpace = true
                    }
                } else {
                    result.append(ch)
                    lastWasSpace = false
                }
            }
        }
        if result.last == " " { result.removeLast() }
        return result
    }
}

extension Habit {
    var color: Color {
        AppPalette(rawValue: colorName)?.color ?? AppColors.accent
    }
}
