import Foundation

/// إعدادات اللغة المحلية للتطبيق مع دعم العربية (RTL) والإنجليزية (LTR)
/// بأرقام لاتينية موحّدة لضمان وضوح القيم والإحصائيات.
nonisolated enum AppLocale {
    static let arabic: Locale = {
        var components = Locale.Components(identifier: "ar_SA")
        components.numberingSystem = "latn"
        return Locale(components: components)
    }()

    static let english: Locale = Locale(identifier: "en_US")

    static var current: Locale {
        AppLanguage.current().locale
    }
}
