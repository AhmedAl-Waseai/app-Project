import SwiftUI
import SwiftData

/// معرفات النوافذ المستقلة على macOS.
/// استخدام `Window(title, id: windowID.rawValue)` يمنع فتح نوافذ مكررة لنفس المساحة
/// ويعيد تركيز النافذة المفتوحة إن كانت موجودة بالفعل.
nonisolated enum WorkspaceWindowID: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case planner = "workspace.planner"
    case goals = "workspace.goals"
    case library = "workspace.library"

    var id: String { rawValue }

    var section: AppSection {
        switch self {
        case .planner: return .planner
        case .goals: return .goals
        case .library: return .library
        }
    }

    var shortTitle: String {
        switch self {
        case .planner: return "المخطط اليومي"
        case .goals: return "الأهداف"
        case .library: return "المكتبة والمعرفة"
        }
    }

    var title: String {
        "\(shortTitle) — نافذة مستقلة"
    }

    var systemImage: String {
        switch self {
        case .planner: return "calendar.day.timeline.left"
        case .goals: return "target"
        case .library: return "books.vertical.fill"
        }
    }

    static func forSection(_ section: AppSection) -> WorkspaceWindowID? {
        allCases.first { $0.section == section }
    }
}

#if os(macOS)
/// حاوية عرض مستقلة لكل نافذة فرعية على macOS:
/// تشارك `ModelContainer` و`AppTheme.shared` مع النافذة الرئيسية،
/// بينما تحتفظ بسياقها الخاص (`AppRouter` و`AppShell`) حتى لا يتداخل تنقل النوافذ أو إغلاقها.
struct MacWorkspaceWindowHostView: View {
    let windowID: WorkspaceWindowID
    let container: ModelContainer
    let theme: AppTheme
    let language: AppLanguage

    @State private var windowRouter: AppRouter
    @State private var windowShell = AppShell()

    init(
        windowID: WorkspaceWindowID,
        container: ModelContainer,
        theme: AppTheme,
        language: AppLanguage
    ) {
        self.windowID = windowID
        self.container = container
        self.theme = theme
        self.language = language
        self._windowRouter = State(initialValue: AppRouter(initialSection: windowID.section))
    }

    var body: some View {
        NavigationStack {
            AppSectionView(section: windowID.section)
        }
        .frame(minWidth: 720, minHeight: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .appScreenBackground()
        .environment(windowRouter)
        .environment(windowShell)
        .environment(theme)
        .appTheme(theme)
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.layoutDirection)
        .modelContainer(container)
        .sheet(isPresented: Binding(
            get: { windowShell.showsSettings },
            set: { windowShell.showsSettings = $0 }
        )) {
            SettingsView(showsCloseButton: true)
                .appSheetPresentation()
        }
        .sheet(item: Binding(
            get: { windowShell.quickAddTarget },
            set: { windowShell.quickAddTarget = $0 }
        ), onDismiss: { windowShell.quickAddTitle = "" }) { target in
            Group {
                switch target {
                case .habit:     AddEditHabitView(initialTitle: windowShell.quickAddTitle)
                case .task:      AddEditTaskView(initialTitle: windowShell.quickAddTitle)
                case .finance:   FinanceQuickEntryView(initialText: windowShell.quickAddTitle)
                case .sleep:     SleepLogEditorView()
                case .goal:      GoalEditorView(initialTitle: windowShell.quickAddTitle)
                case .knowledge: MyLibraryView(showsCloseButton: true)
                }
            }
            .appSheetPresentation()
        }
    }
}

/// أوامر شريط القوائم لفتح النوافذ المستقلة على macOS.
struct MacWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("نوافذ") {
            ForEach(WorkspaceWindowID.allCases) { windowID in
                Button {
                    openWindow(id: windowID.rawValue)
                } label: {
                    Label("فتح \(windowID.shortTitle) في نافذة مستقلة", systemImage: windowID.systemImage)
                }
            }
        }
    }
}
#endif
