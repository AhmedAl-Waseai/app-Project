import SwiftUI

/// التدرجات اللونية المعتمدة في هوية «ضباب الواحة والصنوبر العميق» (Oasis Mist & Deep Pine).
enum AppGradient {
    static let heroDarkEnd = Color(red: 0.051, green: 0.067, blue: 0.067)
    static let heroEmberMid = Color(red: 0.086, green: 0.365, blue: 0.310)
    static let heroAmberGlow = Color(red: 0.851, green: 0.510, blue: 0.169)

    static var hero: LinearGradient {
        LinearGradient(
            colors: [
                AppColors.accent,
                AppColors.signalTeal,
                AppColors.luminousAmber.opacity(0.75)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// تدرج هادئ ومضيء لبطاقة اليوم الرئيسية.
    static var oasisBackdrop: LinearGradient {
        LinearGradient(
            colors: [
                AppColors.accent.opacity(0.11),
                AppColors.signalTeal.opacity(0.05),
                AppColors.luminousAmber.opacity(0.05)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var warmAmberHero: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.851, green: 0.510, blue: 0.169),
                Color(red: 0.055, green: 0.486, blue: 0.400)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var reportSummary: LinearGradient { hero }

    static var tabBarSelection: LinearGradient {
        linear([AppColors.accent, AppColors.signalTeal])
    }

    static var onboardingWelcome: [Color] { [AppColors.brightTeal, AppColors.luminousAmber] }

    static let onboardingReport: [Color] = [
        Color(red: 0.055, green: 0.486, blue: 0.400),
        Color(red: 0.231, green: 0.357, blue: 0.859)
    ]

    static let onboardingReminder: [Color] = [
        Color(red: 0.851, green: 0.510, blue: 0.169),
        Color(red: 0.439, green: 0.282, blue: 0.620)
    ]

    static func linear(_ colors: [Color]) -> LinearGradient {
        LinearGradient(
            colors: colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
