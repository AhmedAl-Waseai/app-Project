import SwiftUI

/// التدرجات اللونية المعتمدة والمتكيّفة مع الهوية اللونية المختارة.
enum AppGradient {
    static var hero: LinearGradient {
        LinearGradient(
            colors: [
                AppColors.accent,
                AppColors.secondaryAccent,
                AppColors.luminousAmber.opacity(0.80)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// تدرج قوس قزح المتعدد الألوان لحلقات التقدم وأشرطة الإنجاز.
    static var rainbowProgress: LinearGradient {
        LinearGradient(
            colors: AppTheme.current.colorIdentity.rainbowProgressColors,
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static var rainbowAngular: AngularGradient {
        let colors = AppTheme.current.colorIdentity.rainbowProgressColors
        return AngularGradient(
            colors: colors + [colors.first ?? AppColors.accent],
            center: .center,
            startAngle: .degrees(-90),
            endAngle: .degrees(270)
        )
    }

    /// تدرج هادئ ومضيء لبطاقة اليوم الرئيسية.
    static var oasisBackdrop: LinearGradient {
        LinearGradient(
            colors: [
                AppColors.accent.opacity(0.16),
                AppColors.secondaryAccent.opacity(0.08),
                AppColors.goalPlum.opacity(0.06)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var warmAmberHero: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.851, green: 0.510, blue: 0.169),
                AppColors.accent
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var reportSummary: LinearGradient { hero }

    static var tabBarSelection: LinearGradient {
        linear([AppColors.accent, AppColors.secondaryAccent])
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
