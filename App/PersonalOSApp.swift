import SwiftUI
import SwiftData
import Observation

@MainActor
@Observable
private final class AppContainerHolder {
    var result: AppModelContainer.OpenResult = AppModelContainer.open()

    func retry() {
        result = AppModelContainer.open()
    }
}

@main
struct PersonalOSApp: App {
    @State private var router = AppRouter()
    @State private var shell = AppShell()
    @State private var theme = AppTheme.shared
    @State private var containerHolder = AppContainerHolder()
    @AppStorage(AppSettingsKeys.language) private var languageRaw = AppLanguage.arabic.rawValue

    private var currentLanguage: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .arabic
    }

    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundColor = .clear
        appearance.shadowColor = .clear
        appearance.backgroundEffect = nil

        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }
    #elseif os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            if let container = containerHolder.result.container {
                AppRootView()
                    .environment(router)
                    .environment(shell)
                    .environment(theme)
                    .environment(\.locale, currentLanguage.locale)
                    .environment(\.layoutDirection, currentLanguage.layoutDirection)
                    .modelContainer(container)
                    #if os(macOS)
                    .frame(minWidth: 860, minHeight: 560)
                    #endif
            } else {
                DatabaseErrorView(
                    message: containerHolder.result.errorMessage ?? "تعذّر فتح قاعدة البيانات.",
                    onRetry: containerHolder.retry
                )
            }
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("عنصر جديد") {
                    shell.handleNewItemCommand(section: router.section)
                }
                .keyboardShortcut(
                    MacKeyboardShortcuts.newItem.keyEquivalent,
                    modifiers: MacKeyboardShortcuts.newItem.eventModifiers
                )
            }
            CommandMenu("أوامر") {
                Button("لوحة الأوامر") {
                    let shouldOpen = !shell.showsCommandPalette
                    _ = shell.dismissTransientOverlays()
                    shell.showsCommandPalette = shouldOpen
                }
                .keyboardShortcut(
                    MacKeyboardShortcuts.commandPalette.keyEquivalent,
                    modifiers: MacKeyboardShortcuts.commandPalette.eventModifiers
                )

                Button("البحث الشامل") {
                    let shouldOpen = !shell.showsQuickFind
                    _ = shell.dismissTransientOverlays()
                    shell.showsQuickFind = shouldOpen
                }
                .keyboardShortcut(
                    MacKeyboardShortcuts.search.keyEquivalent,
                    modifiers: MacKeyboardShortcuts.search.eventModifiers
                )

                Button("إظهار/إخفاء لوحة التفاصيل") {
                    NotificationCenter.default.post(name: .macToggleInspector, object: nil)
                }
                .keyboardShortcut(
                    MacKeyboardShortcuts.toggleInspector.keyEquivalent,
                    modifiers: MacKeyboardShortcuts.toggleInspector.eventModifiers
                )

                Divider()

                Button("إغلاق اللوحات المؤقتة") {
                    _ = shell.dismissTransientOverlays()
                }
            }
            CommandMenu("تنقّل") {
                ForEach(AppSection.allCases) { section in
                    let shortcutIndex = AppSection.allCases.firstIndex(of: section) ?? 0

                    if let shortcut = MacKeyboardShortcuts.navigation(index: shortcutIndex) {
                        Button(section.title) { router.select(section) }
                            .keyboardShortcut(shortcut.keyEquivalent, modifiers: shortcut.eventModifiers)
                    } else {
                        Button(section.title) { router.select(section) }
                    }
                }
            }
            MacWindowCommands()
        }
        #endif

        #if os(macOS)
        workspaceWindow(.planner)
        workspaceWindow(.goals)
        workspaceWindow(.library)

        Settings {
            if let container = containerHolder.result.container {
                SettingsView()
                    .environment(theme)
                    .appTheme(theme)
                    .environment(\.locale, currentLanguage.locale)
                    .environment(\.layoutDirection, currentLanguage.layoutDirection)
                    .modelContainer(container)
            } else {
                DatabaseErrorView(
                    message: containerHolder.result.errorMessage ?? "تعذّر فتح قاعدة البيانات.",
                    onRetry: containerHolder.retry
                )
            }
        }

        MenuBarExtra("Personal OS", systemImage: "checkmark.circle.fill") {
            if let container = containerHolder.result.container {
                MenuBarHabitsView()
                    .environment(theme)
                    .appTheme(theme)
                    .environment(\.locale, currentLanguage.locale)
                    .environment(\.layoutDirection, currentLanguage.layoutDirection)
                    .modelContainer(container)
            } else {
                Text("تعذّر فتح قاعدة البيانات")
                    .padding()
            }
        }
        .menuBarExtraStyle(.window)
        #endif
    }

    #if os(macOS)
    @SceneBuilder
    private func workspaceWindow(_ windowID: WorkspaceWindowID) -> some Scene {
        Window(windowID.title, id: windowID.rawValue) {
            if let container = containerHolder.result.container {
                MacWorkspaceWindowHostView(
                    windowID: windowID,
                    container: container,
                    theme: theme,
                    language: currentLanguage
                )
            } else {
                DatabaseErrorView(
                    message: containerHolder.result.errorMessage ?? "تعذّر فتح قاعدة البيانات.",
                    onRetry: containerHolder.retry
                )
            }
        }
        .defaultSize(width: 980, height: 680)
    }
    #endif
}

#if os(macOS)
private struct MenuBarHabitsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query(sort: \DailyTask.day) private var tasks: [DailyTask]

    private var scheduledHabits: [Habit] {
        habits.filter {
            !HabitManagementPersistence.isArchived($0.id)
                && $0.isScheduled()
                && !$0.isPaused()
        }
    }

    private var pendingTasks: [DailyTask] {
        tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Personal OS — اليوم")
                    .font(.headline)
                Spacer()
                let progress = scheduledHabits.dailyProgress()
                Text("\(progress.done)/\(progress.total)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(AppColors.accent)
            }

            Divider()

            if scheduledHabits.isEmpty {
                Text("لا عادات مجدولة لليوم.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(scheduledHabits.prefix(7)) { habit in
                    let done = habit.isCompleted()
                    Button {
                        withAnimation(.snappy) {
                            _ = ActivityProgressEngine.toggleHabit(habit, source: "menuBarExtra", in: context)
                        }
                        try? context.save()
                        Task { await HabitReminder.refresh(habit: habit) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(done ? habit.color : .secondary)
                            Text(habit.name)
                                .strikethrough(done)
                                .lineLimit(1)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if !pendingTasks.isEmpty {
                Divider()
                Text("مهام متبقية: \(pendingTasks.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(width: 280)
    }
}
#endif

private struct DatabaseErrorView: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text("تعذّر فتح قاعدة البيانات")
                .font(.title2.weight(.semibold))
            Text("بياناتك لم تُستبدل بقاعدة مؤقتة. تحقق من مساحة التخزين ثم حاول مرة أخرى.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Button("إعادة المحاولة", action: onRetry)
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
        .frame(maxWidth: 520, maxHeight: .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.locale, AppLocale.arabic)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
