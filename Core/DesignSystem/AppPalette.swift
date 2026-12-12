import SwiftUI

/// لوحة ألوان التمييز الفرعية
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

/// الهوية اللونية الكاملة للتطبيق (تغيّر الخلفية، البطاقات الزجاجية، الحدود، والتوهج بالكامل).
enum AppColorIdentity: String, CaseIterable, Identifiable, Sendable {
    case emeraldTeal
    case navyCopper
    case crimsonNoir
    case aquaLagoon
    case velvetPlum
    case midnightSteel
    case forestPine
    case sunsetCrimson

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .emeraldTeal:   return isEnglish ? "Emerald Teal" : "زمردي داكن"
        case .navyCopper:    return isEnglish ? "Navy & Copper" : "كحلي نحاسي دافئ"
        case .crimsonNoir:   return isEnglish ? "Crimson Noir" : "أحمر نوار"
        case .aquaLagoon:    return isEnglish ? "Aqua Lagoon" : "أكوا لاغون"
        case .velvetPlum:    return isEnglish ? "Velvet Plum" : "مخملي خوخي"
        case .midnightSteel: return isEnglish ? "Midnight Steel" : "فولاذي ليلي"
        case .forestPine:    return isEnglish ? "Forest Pine" : "صنوبر غابي"
        case .sunsetCrimson: return isEnglish ? "Sunset Crimson" : "غروب قرمزي"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .emeraldTeal:   return isEnglish ? "Default emerald glass" : "الهوية الافتراضية"
        case .navyCopper:    return isEnglish ? "Deep navy-teal & warm copper" : "بحري عميق ونحاسي دافئ"
        case .crimsonNoir:   return isEnglish ? "Pitch black & vivid red" : "أسود قاتم وأحمر جريء"
        case .aquaLagoon:    return isEnglish ? "Navy, cyan & neon mint" : "بحري وسيان ونعناع"
        case .velvetPlum:    return isEnglish ? "Aubergine, rose & peach" : "باذنجاني ووردي ناعم"
        case .midnightSteel: return isEnglish ? "Abyssal slate & silver" : "رمادي فولاذي وفضي"
        case .forestPine:    return isEnglish ? "Deep pine & soft sage" : "صنوبر عميق ومريمية"
        case .sunsetCrimson: return isEnglish ? "Night navy, wine & peach" : "كحلي ونبيذي وخوخي"
        }
    }

    /// اللون الرئيسي للهوية
    var accent: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.063, green: 0.725, blue: 0.506) // #10B981
        case .navyCopper:    Color(red: 0.784, green: 0.514, blue: 0.337) // #C88356
        case .crimsonNoir:   Color(red: 0.875, green: 0.145, blue: 0.192) // #DF2531
        case .aquaLagoon:    Color(red: 0.035, green: 0.820, blue: 0.780) // #09D1C7
        case .velvetPlum:    Color(red: 0.522, green: 0.310, blue: 0.424) // #854F6C
        case .midnightSteel: Color(red: 0.608, green: 0.659, blue: 0.671) // #9BA8AB
        case .forestPine:    Color(red: 0.557, green: 0.714, blue: 0.608) // #8EB69B
        case .sunsetCrimson: Color(red: 0.710, green: 0.102, blue: 0.169) // #B51A2B
        }
    }

    /// لون توهج ثانوي متناسق مع الهوية (مُحسّن للوضع الداكن)
    var secondaryAccent: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.133, green: 0.827, blue: 0.933) // #22D3EE
        case .navyCopper:    Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
        case .crimsonNoir:   Color(red: 1.000, green: 1.000, blue: 1.000) // #FFFFFF
        case .aquaLagoon:    Color(red: 0.502, green: 0.933, blue: 0.596) // #80EE98
        case .velvetPlum:    Color(red: 0.984, green: 0.894, blue: 0.847) // #FBE4D8
        case .midnightSteel: Color(red: 0.800, green: 0.816, blue: 0.812) // #CCD0CF
        case .forestPine:    Color(red: 0.855, green: 0.945, blue: 0.871) // #DAF1DE
        case .sunsetCrimson: Color(red: 1.000, green: 0.647, blue: 0.525) // #FFA586
        }
    }

    /// لون ثانوي عالي التباين للوضع النهاري الفاتح
    var lightSecondaryAccent: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.051, green: 0.580, blue: 0.533) // #0D9488
        case .navyCopper:    Color(red: 0.075, green: 0.306, blue: 0.369) // #134E5E
        case .crimsonNoir:   Color(red: 0.725, green: 0.110, blue: 0.110) // #B91C1C
        case .aquaLagoon:    Color(red: 0.008, green: 0.518, blue: 0.780) // #0284C7
        case .velvetPlum:    Color(red: 0.494, green: 0.133, blue: 0.808) // #7E22CE
        case .midnightSteel: Color(red: 0.200, green: 0.255, blue: 0.333) // #334155
        case .forestPine:    Color(red: 0.082, green: 0.502, blue: 0.239) // #15803D
        case .sunsetCrimson: Color(red: 0.761, green: 0.255, blue: 0.047) // #C2410C
        }
    }

    /// لون النص الناعم المتكيّف مع الوضع الداكن والفاتح
    var softTintText: Color {
        Self.adaptive(light: lightSecondaryAccent, dark: darkSoftTintText)
    }

    /// لون النص الناعم للوضع الداكن (يُستخدم أيضاً في معاينات الهوية الداكنة)
    var darkSoftTintText: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.525, green: 0.937, blue: 0.675) // Soft Mint
        case .navyCopper:    Color(red: 0.910, green: 0.686, blue: 0.529) // #E8AF87
        case .crimsonNoir:   Color(red: 0.980, green: 0.480, blue: 0.500) // Soft Crimson
        case .aquaLagoon:    Color(red: 0.275, green: 0.875, blue: 0.694) // #46DFB1
        case .velvetPlum:    Color(red: 0.875, green: 0.714, blue: 0.698) // #DFB6B2
        case .midnightSteel: Color(red: 0.800, green: 0.816, blue: 0.812) // #CCD0CF
        case .forestPine:    Color(red: 0.855, green: 0.945, blue: 0.871) // #DAF1DE
        case .sunsetCrimson: Color(red: 1.000, green: 0.647, blue: 0.525) // #FFA586
        }
    }

    // MARK: - Dark Mode Surfaces

    var darkBackgroundTop: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.035, green: 0.165, blue: 0.133) // #092A22
        case .navyCopper:    Color(red: 0.035, green: 0.078, blue: 0.098) // #091419
        case .crimsonNoir:   Color(red: 0.000, green: 0.000, blue: 0.000) // #000000
        case .aquaLagoon:    Color(red: 0.129, green: 0.227, blue: 0.345) // #213A58
        case .velvetPlum:    Color(red: 0.098, green: 0.000, blue: 0.098) // #190019
        case .midnightSteel: Color(red: 0.024, green: 0.078, blue: 0.106) // #06141B
        case .forestPine:    Color(red: 0.020, green: 0.122, blue: 0.125) // #051F20
        case .sunsetCrimson: Color(red: 0.086, green: 0.118, blue: 0.184) // #161E2F
        }
    }

    var darkBackgroundMid: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.024, green: 0.118, blue: 0.094) // #061E18
        case .navyCopper:    Color(red: 0.051, green: 0.114, blue: 0.141) // #0D1D24
        case .crimsonNoir:   Color(red: 0.110, green: 0.015, blue: 0.022) // Deep Crimson Shadow
        case .aquaLagoon:    Color(red: 0.047, green: 0.392, blue: 0.471) // #0C6478
        case .velvetPlum:    Color(red: 0.169, green: 0.071, blue: 0.298) // #2B124C
        case .midnightSteel: Color(red: 0.067, green: 0.129, blue: 0.176) // #11212D
        case .forestPine:    Color(red: 0.043, green: 0.169, blue: 0.149) // #0B2B26
        case .sunsetCrimson: Color(red: 0.141, green: 0.184, blue: 0.286) // #242F49
        }
    }

    var darkBackgroundBottom: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.016, green: 0.075, blue: 0.059) // #04130F
        case .navyCopper:    Color(red: 0.071, green: 0.153, blue: 0.188) // #122730
        case .crimsonNoir:   Color(red: 0.030, green: 0.000, blue: 0.004) // Near Black
        case .aquaLagoon:    Color(red: 0.082, green: 0.569, blue: 0.608).opacity(0.65) // #15919B glow
        case .velvetPlum:    Color(red: 0.322, green: 0.169, blue: 0.357) // #522B5B
        case .midnightSteel: Color(red: 0.145, green: 0.216, blue: 0.271) // #253745
        case .forestPine:    Color(red: 0.086, green: 0.220, blue: 0.196) // #163832
        case .sunsetCrimson: Color(red: 0.329, green: 0.102, blue: 0.180) // #541A2E
        }
    }

    var darkCardSurface: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.055, green: 0.192, blue: 0.161).opacity(0.76)
        case .navyCopper:    Color(red: 0.078, green: 0.141, blue: 0.169).opacity(0.82) // #14242B glass
        case .crimsonNoir:   Color(red: 0.875, green: 0.145, blue: 0.192).opacity(0.24) // #DF2531 translucent glass
        case .aquaLagoon:    Color(red: 0.047, green: 0.392, blue: 0.471).opacity(0.55) // #0C6478 glass
        case .velvetPlum:    Color(red: 0.322, green: 0.169, blue: 0.357).opacity(0.62) // #522B5B glass
        case .midnightSteel: Color(red: 0.145, green: 0.216, blue: 0.271).opacity(0.78) // #253745 glass
        case .forestPine:    Color(red: 0.137, green: 0.325, blue: 0.278).opacity(0.68) // #235347 glass
        case .sunsetCrimson: Color(red: 0.220, green: 0.263, blue: 0.345).opacity(0.76) // #384358 glass
        }
    }

    // MARK: - Light Mode Surfaces

    var lightBackground: Color { lightBackgroundTop }

    var lightBackgroundTop: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.902, green: 0.961, blue: 0.933) // #E6F5EE
        case .navyCopper:    Color(red: 0.945, green: 0.957, blue: 0.961) // #F1F4F5
        case .crimsonNoir:   Color(red: 0.988, green: 0.925, blue: 0.933) // #FCECEE
        case .aquaLagoon:    Color(red: 0.886, green: 0.969, blue: 0.965) // #E2F7F6
        case .velvetPlum:    Color(red: 0.961, green: 0.925, blue: 0.957) // #F5ECF4
        case .midnightSteel: Color(red: 0.910, green: 0.933, blue: 0.949) // #E8EEF2
        case .forestPine:    Color(red: 0.898, green: 0.949, blue: 0.918) // #E5F2EA
        case .sunsetCrimson: Color(red: 0.992, green: 0.941, blue: 0.925) // #FDF0EC
        }
    }

    var lightBackgroundMid: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.949, green: 0.980, blue: 0.965) // #F2FAF6
        case .navyCopper:    Color(red: 0.976, green: 0.973, blue: 0.969) // #F9F8F7
        case .crimsonNoir:   Color(red: 0.992, green: 0.965, blue: 0.969) // #FDF6F7
        case .aquaLagoon:    Color(red: 0.949, green: 0.988, blue: 0.984) // #F2FCFB
        case .velvetPlum:    Color(red: 0.984, green: 0.965, blue: 0.980) // #FBF6FA
        case .midnightSteel: Color(red: 0.957, green: 0.969, blue: 0.976) // #F4F7F9
        case .forestPine:    Color(red: 0.953, green: 0.976, blue: 0.961) // #F3F9F5
        case .sunsetCrimson: Color(red: 1.000, green: 0.973, blue: 0.961) // #FFF8F5
        }
    }

    var lightBackgroundBottom: Color {
        switch self {
        case .emeraldTeal:   Color(red: 0.890, green: 0.945, blue: 0.925) // #E3F1EC
        case .navyCopper:    Color(red: 0.957, green: 0.925, blue: 0.902) // #F4ECE6
        case .crimsonNoir:   Color(red: 0.969, green: 0.910, blue: 0.922) // #F7E8EB
        case .aquaLagoon:    Color(red: 0.878, green: 0.949, blue: 0.996) // #E0F2FE
        case .velvetPlum:    Color(red: 0.969, green: 0.925, blue: 0.918) // #F7ECEA
        case .midnightSteel: Color(red: 0.894, green: 0.922, blue: 0.941) // #E4EBF0
        case .forestPine:    Color(red: 0.886, green: 0.937, blue: 0.906) // #E2EFE7
        case .sunsetCrimson: Color(red: 0.976, green: 0.910, blue: 0.925) // #F9E8EC
        }
    }

    var lightCardSurface: Color {
        Color.white.opacity(0.84)
    }

    /// شرائح الألوان المميزة للمعاينة في الإعدادات
    var previewSwatches: [Color] {
        switch self {
        case .emeraldTeal:
            return [Color(red: 0.035, green: 0.165, blue: 0.133), accent, secondaryAccent, darkSoftTintText]
        case .navyCopper:
            return [Color(red: 0.035, green: 0.078, blue: 0.098), Color(red: 0.078, green: 0.141, blue: 0.169), accent, secondaryAccent]
        case .crimsonNoir:
            return [Color.black, accent.opacity(0.45), accent, Color.white]
        case .aquaLagoon:
            return [Color(red: 0.129, green: 0.227, blue: 0.345), Color(red: 0.047, green: 0.392, blue: 0.471), accent, secondaryAccent]
        case .velvetPlum:
            return [Color(red: 0.098, green: 0.000, blue: 0.098), Color(red: 0.322, green: 0.169, blue: 0.357), accent, secondaryAccent]
        case .midnightSteel:
            return [Color(red: 0.024, green: 0.078, blue: 0.106), Color(red: 0.290, green: 0.361, blue: 0.416), accent, secondaryAccent]
        case .forestPine:
            return [Color(red: 0.020, green: 0.122, blue: 0.125), Color(red: 0.137, green: 0.325, blue: 0.278), accent, secondaryAccent]
        case .sunsetCrimson:
            return [Color(red: 0.086, green: 0.118, blue: 0.184), Color(red: 0.329, green: 0.102, blue: 0.180), accent, secondaryAccent]
        }
    }

    /// ألوان التدرج المتعدد لحلقات التقدم وأشرطة الإنجاز حسب كل هوية
    var rainbowProgressColors: [Color] {
        let adaptiveSecondary = Self.adaptive(light: lightSecondaryAccent, dark: secondaryAccent)
        switch self {
        case .emeraldTeal:
            return [
                adaptiveSecondary,
                accent,
                Color(red: 0.659, green: 0.333, blue: 0.969),
                Color(red: 0.961, green: 0.620, blue: 0.043),
                Color(red: 0.984, green: 0.443, blue: 0.522)
            ]
        case .navyCopper:
            return [secondaryAccent, Color(red: 0.075, green: 0.306, blue: 0.369), accent, darkSoftTintText]
        case .crimsonNoir:
            return [accent, Color(red: 1.0, green: 0.38, blue: 0.38), adaptiveSecondary, accent.opacity(0.65)]
        case .aquaLagoon:
            return [Color(red: 0.082, green: 0.569, blue: 0.608), accent, Color(red: 0.275, green: 0.875, blue: 0.694), adaptiveSecondary]
        case .velvetPlum:
            return [Color(red: 0.322, green: 0.169, blue: 0.357), accent, softTintText, adaptiveSecondary]
        case .midnightSteel:
            return [Color(red: 0.290, green: 0.361, blue: 0.416), accent, adaptiveSecondary, accent.opacity(0.75)]
        case .forestPine:
            return [Color(red: 0.137, green: 0.325, blue: 0.278), accent, adaptiveSecondary, Color(red: 0.275, green: 0.875, blue: 0.694)]
        case .sunsetCrimson:
            return [Color(red: 0.329, green: 0.102, blue: 0.180), accent, adaptiveSecondary, Color(red: 0.220, green: 0.263, blue: 0.345)]
        }
    }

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
