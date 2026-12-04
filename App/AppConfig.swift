import Foundation

/// إعدادات المزامنة والمشاركة. غيّر القيم هنا فقط.
enum AppConfig {
    /// معرّف حاوية iCloud. اتركه nil حتى تفعّل iCloud من Xcode (Signing & Capabilities)،
    /// ثم ضع الاسم نفسه، مثال: "iCloud.com.ahmedalwaseai.personalos".
    nonisolated static let cloudKitContainerID: String? = nil
}
