import SwiftUI

enum AppColors {
    /// اللون الأساسي للتطبيق. يقرأ من `AppTheme` حتى تنتشر التغييرات فوراً.
    static var accent: Color {
        AppTheme.current.accent
    }

    // MARK: - Oasis Mist & Deep Pine Palette

    /// الصنوبر العميق (اللون الافتراضي للهوية).
    static let pineJade = Color("AccentColor")

    /// مؤشر اليوم والخط الزمني النشط: Terracotta Rose.
    static let emberCoral = Color(red: 0.878, green: 0.322, blue: 0.376)

    /// تنبيه الاقتراب والسلاسل: Desert Saffron.
    static let luminousAmber = Color(red: 0.851, green: 0.510, blue: 0.169)

    /// المهام والتركيز العميق: Slate Sapphire.
    static let electricIndigo = Color(red: 0.231, green: 0.357, blue: 0.859)

    /// العادات والزخم: Botanical Jade.
    static let brightTeal = Color(red: 0.055, green: 0.486, blue: 0.400)
    static let signalTeal = Color(red: 0.086, green: 0.576, blue: 0.478)

    /// الأهداف: Velvet Aubergine. لون هادئ ومتزن للأهداف طويلة المدى.
    static let goalPlum = Color(red: 0.439, green: 0.282, blue: 0.620)

    /// النوم والتعافي: Soft Indigo & Muted Lavender (لون هادئ ومريح للنوم).
    static let sleepIndigo = Color(red: 0.384, green: 0.400, blue: 0.745)
    static let sleepLavender = Color(red: 0.569, green: 0.545, blue: 0.855)

    /// المالية والدخل: Calm Sage & Warm Gold.
    static let financeSage = Color(red: 0.082, green: 0.490, blue: 0.365)
    static let financeGold = Color(red: 0.780, green: 0.545, blue: 0.145)

    /// الإنجاز والنجاح: Mint Oasis.
    static let emerald = Color(red: 0.071, green: 0.529, blue: 0.416)

    /// المتأخرات والحذف: Warm Crimson.
    static let crimson = Color(red: 0.788, green: 0.231, blue: 0.231)

    // MARK: - Compatibility aliases

    static let brandPurple = electricIndigo
    static let brandGreen = emerald
    static let brandOrange = luminousAmber

    // MARK: - Surfaces & Borders

    /// خلفية الشاشة: Warm Alabaster #F4F5F2 / Dark Midnight Basalt #0D1111.
    static var screenBackground: Color {
        Color("BrandBackground")
    }

    /// خلفية الأسطح المرتفعة: Pure Ivory #FFFFFF / Dark Elevated Basalt #151B1B.
    static var cardBackground: Color {
        Color("BrandCard")
    }

    /// سطح ثانوي هادئ للحقول والعناصر المجمّعة.
    static var secondarySurface: Color {
        Color.primary.opacity(0.042)
    }

    /// حد رفيع 1pt يفصل الأسطح بدقة دون ظلال ثقيلة.
    static var cardStroke: Color {
        Color.primary.opacity(0.075)
    }

    /// فاصل دقيق بين صفوف القوائم المجمّعة.
    static var rowSeparator: Color {
        Color.primary.opacity(0.065)
    }

    static let secondaryText = Color.secondary
    static let warning = luminousAmber
    static let danger = crimson
    static let success = emerald
}
