import Foundation

/// فترات الأذكار المدعومة في روابط الودجت العميقة.
nonisolated enum WidgetAdhkarPeriodLink: String, Codable, Equatable, Sendable {
    case morning
    case evening
}

/// وجهات الروابط العميقة القابلة للبناء من الودجت والتطبيق دون اعتماد على نماذج واجهة التطبيق.
nonisolated enum WidgetDeepLinkDestination: Equatable, Sendable {
    case home
    case habit(String)
    case task(String)
    case goal(String)
    case adhkar(WidgetAdhkarPeriodLink)
    case book(String)
}

/// باني روابط عميقة نقي مشترك بين التطبيق وهدف الودجت.
nonisolated enum WidgetDeepLinkBuilder {
    static let scheme = "personalos"

    static func url(for destination: WidgetDeepLinkDestination) -> URL {
        let fallback = URL(string: "\(scheme)://home")!
        switch destination {
        case .home:
            return fallback
        case .habit(let id):
            return makeURL(host: "habit", segment: id) ?? fallback
        case .task(let id):
            return makeURL(host: "task", segment: id) ?? fallback
        case .goal(let id):
            return makeURL(host: "goal", segment: id) ?? fallback
        case .adhkar(let period):
            return makeURL(host: "adhkar", segment: period.rawValue) ?? fallback
        case .book(let id):
            return makeURL(host: "book", segment: id) ?? fallback
        }
    }

    private static func makeURL(host: String, segment: String) -> URL? {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "\(scheme)://\(host)/\(encoded)")
    }
}
