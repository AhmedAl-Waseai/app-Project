import Observation

/// Single source of truth for the selected top-level Personal OS module.
///
/// Views read `section` but change it through `select(_:)`, keeping tab taps,
/// dashboard cards, macOS menu commands, and notification deep links on one
/// path.
@MainActor
@Observable
final class AppRouter {
    private(set) var section: AppSection

    init(initialSection: AppSection = .dashboard) {
        self.section = initialSection
    }

    func select(_ section: AppSection) {
        self.section = section
    }
}

/// منسق حالة التنقل لبوابة «المساحات» على iPhone:
/// يضمن أن الضغط الأول على تبويب المساحات يفتح قائمة المساحات (`WorkspacesHubView`)
/// دون دفع «الأهداف» تلقائياً، ويدعم الدفع المباشر للروابط العميقة والرجوع للقائمة.
@MainActor
struct WorkspacesNavigationCoordinator: Equatable, Sendable {
    var path: [AppSection] = []
    private(set) var suppressNextWorkspacePush = false

    mutating func selectWorkspacesTab(router: AppRouter) {
        if router.section.isWorkspaceDestination {
            path = []
        } else {
            suppressNextWorkspacePush = true
            path = []
            router.select(.goals)
        }
    }

    mutating func handleRouterSectionChange(_ newSection: AppSection) {
        if !newSection.isWorkspaceDestination {
            suppressNextWorkspacePush = false
            path = []
            return
        }

        if suppressNextWorkspacePush {
            suppressNextWorkspacePush = false
            if !path.isEmpty {
                path = []
            }
        } else if path.last != newSection {
            path = [newSection]
        }
    }

    mutating func syncPathChange(_ newPath: [AppSection], router: AppRouter) {
        path = newPath
        if let top = newPath.last, top.isWorkspaceDestination, router.section != top {
            router.select(top)
        }
    }

    mutating func openWorkspaceDestination(_ section: AppSection, router: AppRouter) {
        guard section.isWorkspaceDestination else {
            router.select(section)
            return
        }
        suppressNextWorkspacePush = false
        if path.last != section {
            path = [section]
        }
        if router.section != section {
            router.select(section)
        }
    }

    mutating func popToHub() {
        path = []
    }
}
