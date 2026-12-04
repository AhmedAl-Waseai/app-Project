import SwiftUI

/// لوحة الألوان المشتركة بين كل الوحدات
enum AppPalette: String, CaseIterable, Identifiable {
    case blue, green, orange, red, purple, pink, teal, indigo

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue:   .blue
        case .green:  .green
        case .orange: .orange
        case .red:    .red
        case .purple: .purple
        case .pink:   .pink
        case .teal:   .teal
        case .indigo: .indigo
        }
    }

    var title: String {
        switch self {
        case .blue:   "أزرق"
        case .green:  "أخضر"
        case .orange: "برتقالي"
        case .red:    "أحمر"
        case .purple: "بنفسجي"
        case .pink:   "وردي"
        case .teal:   "تركوازي"
        case .indigo: "نيلي"
        }
    }
}
