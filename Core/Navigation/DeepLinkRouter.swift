import Foundation

/// الوجهات المدعومة للروابط العميقة (`personalos://...`).
nonisolated enum DeepLinkDestination: Equatable, Sendable {
    case home
    case habit(UUID)
    case task(UUID)
    case goal(UUID)
    case adhkar(AdhkarPeriod)
    case book(UUID)
}

/// محلّل روابط عميقة نقي وقابل للاختبار لمخطط `personalos://`.
nonisolated enum DeepLinkRouter {
    static let scheme = WidgetDeepLinkBuilder.scheme

    /// يحلل رابطاً وارداً إلى وجهة معروفة، أو يعيد `nil` إذا كان المخطط أو المسار أو المعرف غير صالح.
    static func parse(_ url: URL) -> DeepLinkDestination? {
        guard let urlScheme = url.scheme?.lowercased(), urlScheme == scheme else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let pathParts = url.pathComponents.filter { $0 != "/" }

        let route: String
        let argument: String?

        if !host.isEmpty {
            route = host
            argument = pathParts.first
        } else if let first = pathParts.first?.lowercased() {
            route = first
            argument = pathParts.dropFirst().first
        } else {
            return nil
        }

        switch route {
        case "home":
            return pathParts.isEmpty || host.isEmpty ? .home : nil

        case "habit":
            guard let idString = argument, let uuid = UUID(uuidString: idString) else { return nil }
            return .habit(uuid)

        case "task":
            guard let idString = argument, let uuid = UUID(uuidString: idString) else { return nil }
            return .task(uuid)

        case "goal":
            guard let idString = argument, let uuid = UUID(uuidString: idString) else { return nil }
            return .goal(uuid)

        case "book":
            guard let idString = argument, let uuid = UUID(uuidString: idString) else { return nil }
            return .book(uuid)

        case "adhkar":
            guard let periodRaw = argument?.lowercased() else { return nil }
            switch periodRaw {
            case "morning": return .adhkar(.morning)
            case "evening": return .adhkar(.evening)
            default: return nil
            }

        default:
            return nil
        }
    }

    /// يبني رابطاً عميقاً صالحاً لوجهة محددة (للاستخدام في الودجت والاختبارات).
    static func url(for destination: DeepLinkDestination) -> URL {
        switch destination {
        case .home:
            return WidgetDeepLinkBuilder.url(for: .home)
        case .habit(let id):
            return WidgetDeepLinkBuilder.url(for: .habit(id.uuidString))
        case .task(let id):
            return WidgetDeepLinkBuilder.url(for: .task(id.uuidString))
        case .goal(let id):
            return WidgetDeepLinkBuilder.url(for: .goal(id.uuidString))
        case .adhkar(let period):
            let mapped: WidgetAdhkarPeriodLink = period == .evening ? .evening : .morning
            return WidgetDeepLinkBuilder.url(for: .adhkar(mapped))
        case .book(let id):
            return WidgetDeepLinkBuilder.url(for: .book(id.uuidString))
        }
    }

    /// يوجّه الرابط العميق إلى حالة التنقل الفعلية في التطبيق، ويعيد التوجيه للرئيسية بهدوء عند غياب العنصر.
    @MainActor
    static func apply(
        _ url: URL,
        router: AppRouter,
        shell: AppShell,
        activeHabitIDs: Set<UUID>,
        taskIDs: Set<UUID>,
        goalIDs: Set<UUID>,
        linkedBookHabitID: (UUID) -> UUID?
    ) {
        guard let destination = parse(url) else { return }
        shell.showsQuickComposer = false
        shell.showsSettings = false
        switch destination {
        case .home:
            router.select(.dashboard)
        case .habit(let id):
            guard activeHabitIDs.contains(id) else {
                router.select(.dashboard)
                return
            }
            shell.pendingTappedHabitID = id
            router.select(.habits)
        case .task(let id):
            guard taskIDs.contains(id) else {
                router.select(.dashboard)
                return
            }
            shell.pendingTappedTaskID = id
            router.select(.tasks)
        case .goal(let id):
            guard goalIDs.contains(id) else {
                router.select(.dashboard)
                return
            }
            shell.pendingTappedGoalID = id
            router.select(.goals)
        case .adhkar(let period):
            shell.activeAdhkarPeriod = period
        case .book(let id):
            if activeHabitIDs.contains(id) {
                shell.pendingTappedBookHabitID = id
                router.select(.habits)
            } else if let linkedID = linkedBookHabitID(id), activeHabitIDs.contains(linkedID) {
                shell.pendingTappedBookHabitID = linkedID
                router.select(.habits)
            } else {
                router.select(.dashboard)
            }
        }
    }
}
