import Foundation

extension Notification.Name {
    /// يطلب من الوحدة الحالية تركيز حقل البحث (⌘F).
    static let macFocusSearch = Notification.Name("personalOS.macFocusSearch")
    /// يطلب من الوحدة الحالية إظهار/إخفاء Inspector (⌥⌘I).
    static let macToggleInspector = Notification.Name("personalOS.macToggleInspector")
}

/// إجراء تنفذه لوحة الأوامر عبر الخدمات الحالية فقط.
enum CommandPaletteAction: Equatable, Sendable {
    case navigate(AppSection)
    case quickCapture
    case create(QuickAddTarget)
    case focusSearch
    case toggleInspector
    case openSettings
    case openWindow(WorkspaceWindowID)
}

struct CommandPaletteCommand: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let shortcut: String?
    let category: String
    let action: CommandPaletteAction
}

/// كتالوج أوامر حتمي مبني على `AppSection` والخدمات الموجودة.
@MainActor
enum CommandPaletteCatalog {
    static func commands(
        for section: AppSection,
        language: AppLanguage = .current()
    ) -> [CommandPaletteCommand] {
        let isEnglish = language == .english
        let navigation = AppSection.allCases.enumerated().map { index, item -> CommandPaletteCommand in
            let shortcut: String? = index < 9 ? "⌘\(index + 1)" : nil
            return CommandPaletteCommand(
                id: "nav.\(item.rawValue)",
                title: item.title,
                subtitle: item.subtitle,
                systemImage: item.systemImage,
                shortcut: shortcut,
                category: isEnglish ? "Navigate" : "تنقّل",
                action: .navigate(item)
            )
        }

        var creation: [CommandPaletteCommand] = []
        let contextualTarget = contextualCreationTarget(for: section)
        if let target = contextualTarget {
            creation.append(
                CommandPaletteCommand(
                    id: "create.\(target.rawValue)",
                    title: creationTitle(for: target, isEnglish: isEnglish),
                    subtitle: isEnglish ? "Create in the current module" : "إنشاء عنصر في الوحدة الحالية",
                    systemImage: target.systemImage,
                    shortcut: "⌘N",
                    category: isEnglish ? "Create" : "إنشاء",
                    action: .create(target)
                )
            )
        } else {
            creation.append(
                CommandPaletteCommand(
                    id: "create.quickCapture",
                    title: isEnglish ? "Quick Capture" : "إضافة سريعة",
                    subtitle: isEnglish ? "Capture a task, habit, goal, or note" : "التقط مهمة أو عادة أو هدفاً أو ملاحظة",
                    systemImage: "bolt.fill",
                    shortcut: "⌘N",
                    category: isEnglish ? "Create" : "إنشاء",
                    action: .quickCapture
                )
            )
        }

        let allTargets: [QuickAddTarget] = [.task, .habit, .goal, .finance, .sleep, .knowledge]
        for target in allTargets where target != contextualTarget {
            creation.append(
                CommandPaletteCommand(
                    id: "create.\(target.rawValue)",
                    title: creationTitle(for: target, isEnglish: isEnglish),
                    subtitle: isEnglish ? "Open creation form" : "فتح نموذج الإنشاء",
                    systemImage: target.systemImage,
                    shortcut: nil,
                    category: isEnglish ? "Create" : "إنشاء",
                    action: .create(target)
                )
            )
        }

        let actions = [
            CommandPaletteCommand(
                id: "action.quickCapture",
                title: isEnglish ? "Smart Quick Capture" : "الإضافة السريعة الذكية",
                subtitle: isEnglish ? "Open the capture overlay" : "افتح نافذة الالتقاط السريع",
                systemImage: "bolt.circle.fill",
                shortcut: nil,
                category: isEnglish ? "Actions" : "إجراءات",
                action: .quickCapture
            ),
            CommandPaletteCommand(
                id: "action.focusSearch",
                title: isEnglish ? "Search Current Module" : "البحث في الوحدة الحالية",
                subtitle: isEnglish ? "Focus the module search field" : "ركّز حقل البحث داخل الوحدة",
                systemImage: "magnifyingglass",
                shortcut: "⌘F",
                category: isEnglish ? "Actions" : "إجراءات",
                action: .focusSearch
            ),
            CommandPaletteCommand(
                id: "action.toggleInspector",
                title: isEnglish ? "Toggle Inspector" : "إظهار/إخفاء لوحة التفاصيل",
                subtitle: isEnglish ? "Show or hide contextual details" : "اعرض أو أخفِ التفاصيل السياقية",
                systemImage: "sidebar.right",
                shortcut: "⌥⌘I",
                category: isEnglish ? "Actions" : "إجراءات",
                action: .toggleInspector
            ),
            CommandPaletteCommand(
                id: "action.settings",
                title: isEnglish ? "Settings" : "الإعدادات",
                subtitle: isEnglish ? "Open appearance and app settings" : "افتح إعدادات المظهر والتطبيق",
                systemImage: "gearshape",
                shortcut: "⌘,",
                category: isEnglish ? "Actions" : "إجراءات",
                action: .openSettings
            )
        ]

        let windowCommands = WorkspaceWindowID.allCases.map { windowID in
            CommandPaletteCommand(
                id: "window.\(windowID.rawValue)",
                title: isEnglish ? "Open \(windowID.shortTitle) Window" : "فتح \(windowID.shortTitle) في نافذة مستقلة",
                subtitle: isEnglish ? "Open in a separate window" : "فتح المساحة في نافذة مستقلة",
                systemImage: windowID.systemImage,
                shortcut: nil,
                category: isEnglish ? "Windows" : "نوافذ",
                action: .openWindow(windowID)
            )
        }

        return creation + navigation + windowCommands + actions
    }

    static func contextualCreationTarget(for section: AppSection) -> QuickAddTarget? {
        switch section {
        case .tasks: return .task
        case .habits: return .habit
        case .goals: return .goal
        case .finance: return .finance
        case .sleep: return .sleep
        case .library, .wellbeing, .collections: return .knowledge
        case .dashboard, .planner, .analytics: return nil
        }
    }

    private static func creationTitle(for target: QuickAddTarget, isEnglish: Bool) -> String {
        switch target {
        case .task: return isEnglish ? "New Task" : "مهمة جديدة"
        case .habit: return isEnglish ? "New Habit" : "عادة جديدة"
        case .goal: return isEnglish ? "New Goal" : "هدف جديد"
        case .finance: return isEnglish ? "New Transaction" : "معاملة مالية جديدة"
        case .sleep: return isEnglish ? "Log Sleep" : "تسجيل نوم"
        case .knowledge: return isEnglish ? "Add Knowledge Item" : "إضافة عنصر معرفة"
        }
    }
}

nonisolated enum CommandPaletteEngine {
    static func filter(_ commands: [CommandPaletteCommand], query: String) -> [CommandPaletteCommand] {
        let normalized = normalize(query)
        guard !normalized.isEmpty else { return commands }
        return commands.filter { command in
            let haystack = normalize(
                [command.title, command.subtitle, command.category, command.shortcut ?? ""]
                    .joined(separator: " ")
            )
            return haystack.contains(normalized)
        }
    }

    static func normalizedSelection(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    static func movedSelection(_ index: Int, delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let raw = index + delta
        if raw < 0 { return count - 1 }
        if raw >= count { return 0 }
        return raw
    }

    static func normalize(_ text: String) -> String {
        let folded = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: AppLocale.arabic)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "ـ", with: "")
        let stripped = folded.unicodeScalars.filter { scalar in
            let v = scalar.value
            let isArabicDiacritic = (v >= 0x064B && v <= 0x065F) || v == 0x0670
            return !isArabicDiacritic
        }
        return String(String.UnicodeScalarView(stripped))
    }
}

/// ينفذ الأوامر عبر `AppRouter` و`AppShell`، دون أي تعديل تلقائي على بيانات المستخدم.
@MainActor
struct CommandPaletteExecutor {
    let router: AppRouter
    let shell: AppShell
    var openWindowHandler: ((WorkspaceWindowID) -> Void)? = nil

    func execute(_ command: CommandPaletteCommand) {
        execute(command.action)
    }

    func execute(_ action: CommandPaletteAction) {
        shell.showsCommandPalette = false
        shell.showsQuickFind = false
        shell.showsQuickComposer = false
        switch action {
        case .navigate(let section):
            router.select(section)
        case .quickCapture:
            shell.quickAddTarget = nil
            shell.showsQuickComposer = true
        case .create(let target):
            shell.presentQuickAdd(target)
        case .focusSearch:
            shell.showsQuickFind = true
        case .toggleInspector:
            NotificationCenter.default.post(name: .macToggleInspector, object: nil)
        case .openSettings:
            shell.showsSettings = true
        case .openWindow(let windowID):
            openWindowHandler?(windowID)
        }
    }
}

private extension QuickAddTarget {
    var systemImage: String {
        switch self {
        case .task: return "checklist"
        case .habit: return "checkmark.circle.fill"
        case .goal: return "target"
        case .finance: return "banknote.fill"
        case .sleep: return "moon.stars.fill"
        case .knowledge: return "books.vertical.fill"
        }
    }
}
