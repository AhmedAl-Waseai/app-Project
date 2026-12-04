import SwiftUI

extension ItemGroup {
    var color: Color {
        AppPalette(rawValue: colorName)?.color ?? AppColors.accent
    }
}

enum GroupIcons {
    static let all: [String] = [
        "sunrise.fill", "book.closed.fill", "moon.stars.fill", "briefcase.fill",
        "house.fill", "dumbbell.fill", "heart.fill", "cart.fill",
        "laptopcomputer", "star.fill", "folder.fill", "leaf.fill"
    ]

    static func title(for symbol: String) -> String {
        switch symbol {
        case "sunrise.fill":     "صباح"
        case "book.closed.fill": "دراسة"
        case "moon.stars.fill":  "مساء"
        case "briefcase.fill":   "عمل"
        case "house.fill":       "منزل"
        case "dumbbell.fill":    "رياضة"
        case "heart.fill":       "صحة"
        case "cart.fill":        "تسوق"
        case "laptopcomputer":   "حاسب"
        case "star.fill":        "نجمة"
        case "folder.fill":      "مجلد"
        case "leaf.fill":        "طبيعة"
        default:                 "أيقونة"
        }
    }
}
