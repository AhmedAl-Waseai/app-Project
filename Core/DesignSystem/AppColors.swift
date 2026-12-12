import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum AppColors {
    /// الهوية اللونية النشطة حالياً.
    static var identity: AppColorIdentity {
        AppTheme.current.colorIdentity
    }

    /// اللون الأساسي للتطبيق. يقرأ من `AppTheme` حتى تنتشر التغييرات فوراً.
    static var accent: Color {
        AppTheme.current.accent
    }

    /// لون التوهج الثانوي المتناسق مع الهوية النشطة.
    static var secondaryAccent: Color {
        identity.secondaryAccent
    }

    /// لون النص الناعم (للتاريخ والتسميات اللطيفة).
    static var softMintText: Color {
        adaptive(light: accent, dark: identity.softTintText)
    }

    // MARK: - Oasis Mist & Deep Pine / Emerald Palette

    /// الصنوبر العميق (اللون الافتراضي للهوية).
    static let pineJade = Color(red: 0.063, green: 0.725, blue: 0.506)

    /// مؤشر اليوم والخط الزمني النشط: Terracotta Rose / Coral.
    static let emberCoral = Color(red: 0.945, green: 0.365, blue: 0.420)

    /// تنبيه الاقتراب والسلاسل: Warm Amber.
    static let luminousAmber = Color(red: 0.961, green: 0.620, blue: 0.043)

    /// المهام والتركيز العميق: Electric Indigo / Cyan-Blue.
    static let electricIndigo = Color(red: 0.231, green: 0.510, blue: 0.965)

    /// العادات والزخم: Botanical Jade / Emerald.
    static let brightTeal = Color(red: 0.055, green: 0.647, blue: 0.533)
    static let signalTeal = Color(red: 0.086, green: 0.725, blue: 0.580)

    /// الأهداف: Velvet Aubergine / Neon Purple.
    static let goalPlum = Color(red: 0.608, green: 0.349, blue: 0.941)

    /// النوم والتعافي: Soft Indigo & Muted Lavender.
    static let sleepIndigo = Color(red: 0.486, green: 0.478, blue: 0.902)
    static let sleepLavender = Color(red: 0.627, green: 0.596, blue: 0.941)

    /// المالية والدخل: Calm Sage & Warm Gold.
    static let financeSage = Color(red: 0.063, green: 0.725, blue: 0.506)
    static let financeGold = Color(red: 0.918, green: 0.678, blue: 0.216)

    /// الإنجاز والنجاح: Emerald.
    static let emerald = Color(red: 0.063, green: 0.725, blue: 0.506)

    /// المتأخرات والحذف: Warm Crimson.
    static let crimson = Color(red: 0.937, green: 0.267, blue: 0.267)

    // MARK: - Compatibility aliases

    static let brandPurple = electricIndigo
    static let brandGreen = emerald
    static let brandOrange = luminousAmber

    // MARK: - Surfaces & Borders (Adaptive to AppVisualTheme + AppColorIdentity)

    /// خلفية الشاشة المتكيّفة مع الثيم البصري والهوية اللونية المختارة.
    static var screenBackground: Color {
        let vt = AppTheme.current.visualTheme
        let id = identity
        switch vt {
        case .classic:
            return adaptive(light: id.lightBackground, dark: id.darkBackgroundTop)
        case .frost:
            return adaptive(
                light: ThemeTokens.resolve(for: .frost, colorScheme: .light).canvasMid,
                dark: ThemeTokens.resolve(for: .frost, colorScheme: .dark).canvasMid
            )
        case .aurora:
            return adaptive(
                light: ThemeTokens.resolve(for: .aurora, colorScheme: .light).canvasMid,
                dark: ThemeTokens.resolve(for: .aurora, colorScheme: .dark).canvasMid
            )
        }
    }

    /// تدرج خلفية الشاشة الغني في الوضع الداكن والفاتح.
    static func screenGradient(for colorScheme: ColorScheme) -> LinearGradient {
        let tokens = ThemeTokens.resolve(
            for: AppTheme.current.visualTheme,
            colorScheme: colorScheme,
            colorIdentity: identity
        )
        return LinearGradient(
            colors: [tokens.canvasTop, tokens.canvasMid, tokens.canvasBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// خلفية البطاقات المتكيّفة مع الثيم البصري (زجاجية في الوضعين الداكن والفاتح).
    static var cardBackground: Color {
        let vt = AppTheme.current.visualTheme
        let id = identity
        return adaptive(
            light: ThemeTokens.resolve(for: vt, colorScheme: .light, colorIdentity: id).cardFill,
            dark: ThemeTokens.resolve(for: vt, colorScheme: .dark, colorIdentity: id).cardFill
        )
    }

    /// سطح ثانوي هادئ للحقول والعناصر المجمّعة.
    static var secondarySurface: Color {
        let vt = AppTheme.current.visualTheme
        let id = identity
        return adaptive(
            light: ThemeTokens.resolve(for: vt, colorScheme: .light, colorIdentity: id).fieldFill,
            dark: ThemeTokens.resolve(for: vt, colorScheme: .dark, colorIdentity: id).fieldFill
        )
    }

    /// حد رفيع مضيء متناسق مع الثيم البصري.
    static var cardStroke: Color {
        let vt = AppTheme.current.visualTheme
        let id = identity
        return adaptive(
            light: ThemeTokens.resolve(for: vt, colorScheme: .light, colorIdentity: id).cardStroke,
            dark: ThemeTokens.resolve(for: vt, colorScheme: .dark, colorIdentity: id).cardStroke
        )
    }

    /// فاصل دقيق بين صفوف القوائم المجمّعة.
    static var rowSeparator: Color {
        let vt = AppTheme.current.visualTheme
        let id = identity
        return adaptive(
            light: ThemeTokens.resolve(for: vt, colorScheme: .light, colorIdentity: id).divider,
            dark: ThemeTokens.resolve(for: vt, colorScheme: .dark, colorIdentity: id).divider
        )
    }

    static let secondaryText = Color.secondary
    static let warning = luminousAmber
    static let danger = crimson
    static let success = emerald

    // MARK: - Adaptive Color Helper

    private static func adaptive(light: Color, dark: Color) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #elseif canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? NSColor(dark) : NSColor(light)
        })
        #else
        dark
        #endif
    }
}
