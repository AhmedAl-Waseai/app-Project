import SwiftUI

/// نظام التوكنات الموحّد لهوية "الواحة الهادئة" (Calm Oasis Studio) في Personal OS 2.
///
/// يجمع هذا الملف التوكنات المكملة التي كانت متفرقة كقيم رقمية ثابتة
/// (أحجام الأيقونات، حدود البطاقات، مدد الحركة، وأدوار الخامات) فوق الأساس القائم
/// في `AppColors` و`AppTypography` و`AppSpacing` و`AppRadius` و`ThemeTokens` دون تكرارها.
enum DesignTokens {
    /// أحجام الأيقونات القياسية عبر التطبيق.
    enum IconSize {
        static let xs: CGFloat = 12
        static let sm: CGFloat = 16
        static let md: CGFloat = 20
        static let lg: CGFloat = 28
        static let hero: CGFloat = 40
    }

    /// سماكات الحدود الفاصلة والبطاقات.
    enum Border {
        static let hairline: CGFloat = 0.75
        static let standard: CGFloat = 1.0
        static let emphasized: CGFloat = 1.5
    }

    /// مدد ومنحنيات الحركة الموحدة مع احترام `Reduce Motion`.
    enum Motion {
        static let snappyDuration: Double = 0.25
        static let smoothDuration: Double = 0.30
        static let quickFadeDuration: Double = 0.15

        static let snappy: Animation = .snappy(duration: snappyDuration)
        static let smooth: Animation = .smooth(duration: smoothDuration)
        static let springDrawer: Animation = .spring(response: 0.34, dampingFraction: 0.85)

        static func resolve(_ animation: Animation, reduceMotion: Bool) -> Animation? {
            reduceMotion ? .easeInOut(duration: quickFadeDuration) : animation
        }
    }

    /// أدوار الخامات البصرية (Materials):
    /// - `chrome`: لشريط التبويب العائم وعناصر التحكم العائمة فقط.
    /// - `solidCard`: للبطاقات الغنية بالنصوص لضمان القراءة المريحة.
    enum MaterialRole {
        case chrome
        case solidCard
    }

    /// أحجام أهداف اللمس الدنيا (تضمن 44×44pt على iOS).
    enum HitTarget {
        static var minimum: CGFloat {
            #if os(iOS)
            44
            #else
            28
            #endif
        }
    }

    /// الألوان الدلالية للمجالات (مقيدة للشارات والحدود والأيقونات لا للخلفيات الصاخبة).
    enum DomainColor {
        case today
        case planner
        case tasks
        case habits
        case goals
        case analytics
        case sleep
        case finance
        case library
        case wellbeing
        case collections
        case warning
        case danger
        case success

        var color: Color {
            switch self {
            case .today:       AppColors.pineJade
            case .planner:     AppColors.electricIndigo
            case .tasks:       AppColors.electricIndigo
            case .habits:      AppColors.brightTeal
            case .goals:       AppColors.goalPlum
            case .analytics:   AppColors.signalTeal
            case .sleep:       AppColors.sleepIndigo
            case .finance:     AppColors.financeSage
            case .library:     AppColors.luminousAmber
            case .wellbeing:   AppColors.emerald
            case .collections: AppColors.sleepLavender
            case .warning:     AppColors.luminousAmber
            case .danger:      AppColors.crimson
            case .success:     AppColors.emerald
            }
        }
    }
}
