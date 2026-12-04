import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#endif

/// Application composition root and window-level navigation shell.
///
/// macOS uses a balanced, keyboard-first `NavigationSplitView` sidebar workspace;
/// iOS uses a native `TabView` with scroll-aware minimization. Both share
/// `AppRouter`, `AppShell`, and `AppTheme` as the single source of truth.
struct AppRootView: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Habit.createdAt) private var habits: [Habit]
    @Query private var tasks: [DailyTask]
    @Query private var goals: [Goal]

    @AppStorage(AppSettingsKeys.onboarding) private var hasCompletedOnboarding = false

    @State private var showsOnboarding = false
    @State private var dayRefreshToken = 0

    var body: some View {
        content
            // Theme changes are observed by SwiftUI; only a day-boundary refresh
            // should reset date-derived view state, not a palette or typography change.
            .id(dayRefreshToken)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appTheme(theme)
            .task { await refreshReminders(habits: habits) }
            .task { WidgetSync.refresh(in: context) }
            .task { repairDuplicateLogs() }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
                WidgetSync.scheduleRefresh(in: context)
            }
            .onReceive(NotificationCenter.default.publisher(for: .habitReminderTapped)) { notification in
                guard let rawID = notification.userInfo?["habitID"] as? String,
                      let habitID = UUID(uuidString: rawID) else { return }
                shell.pendingTappedHabitID = habitID
                router.select(.habits)
            }
            .onReceive(NotificationCenter.default.publisher(for: .habitReminderCompleted)) { notification in
                guard let rawID = notification.userInfo?["habitID"] as? String,
                      let habitID = UUID(uuidString: rawID),
                      let habit = habits.first(where: { $0.id == habitID }) else { return }
                if !habit.isCompleted() {
                    habit.toggle(in: context)
                    try? context.save()
                    WidgetSync.refresh(in: context)
                    Task { await HabitReminder.refresh(habit: habit) }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    WidgetSync.flushPendingRefresh(in: context)
                    #if os(iOS)
                    showsDashboardAddPicker = false
                    showsMoreTray = false
                    #endif
                    return
                }
                WidgetSync.scheduleRefresh(in: context, delay: .milliseconds(250))
                Task { await refreshReminders(habits: habits) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                handleDayOrTimeZoneChange()
            }
            #if os(iOS)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                handleDayOrTimeZoneChange()
            }
            #elseif os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                handleDayOrTimeZoneChange()
            }
            #endif
            .onAppear {
                if !hasCompletedOnboarding {
                    showsOnboarding = true
                }
            }
            .sheet(isPresented: settingsBinding) {
                SettingsView(showsCloseButton: true)
                    .appSheetPresentation()
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showsOnboarding) {
                OnboardingView {
                    hasCompletedOnboarding = true
                    showsOnboarding = false
                }
            }
            #elseif os(macOS)
            .sheet(isPresented: $showsOnboarding) {
                OnboardingView {
                    hasCompletedOnboarding = true
                    showsOnboarding = false
                }
                .interactiveDismissDisabled()
            }
            #endif
    }

    private var settingsBinding: Binding<Bool> {
        Binding(
            get: { shell.showsSettings },
            set: { shell.showsSettings = $0 }
        )
    }

    private var quickAddBinding: Binding<QuickAddTarget?> {
        Binding(
            get: { shell.quickAddTarget },
            set: { shell.quickAddTarget = $0 }
        )
    }

    private func refreshReminders(habits: [Habit]) async {
        await HabitReminder.refreshAll(habits: habits)
    }

    private func handleDayOrTimeZoneChange() {
        dayRefreshToken += 1
        WidgetSync.refresh(in: context)
        Task { await refreshReminders(habits: habits) }
    }

    private func repairDuplicateLogs() {
        let removed = HabitLogService.dedupeAll(in: context)
        guard removed > 0 else { return }
        try? context.save()
        WidgetSync.refresh(in: context)
    }

    // MARK: - iPhone / iPad

    #if os(iOS)
    private enum IOSTab: Hashable {
        case section(AppSection)
        case more
        case add

        init(_ section: AppSection, primarySections: [AppSection]) {
            if primarySections.contains(section) {
                self = .section(section)
            } else {
                self = .more
            }
        }
    }

    @State private var showsDashboardAddPicker = false
    @State private var showsMoreTray = false
    @State private var activeOverflowSection: AppSection = .sleep

    private var iosTabSelection: Binding<IOSTab> {
        let primary = theme.primaryIOSSections
        return Binding(
            get: { IOSTab(router.section, primarySections: primary) },
            set: { newValue in
                switch newValue {
                case .section(let section):
                    showsMoreTray = false
                    router.select(section)
                case .more:
                    showsDashboardAddPicker = false
                    if !theme.overflowIOSSections.contains(activeOverflowSection),
                       let fallback = theme.overflowIOSSections.first {
                        activeOverflowSection = fallback
                    }
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        showsMoreTray.toggle()
                    }
                case .add:
                    showsMoreTray = false
                    switch router.section {
                    case .dashboard:
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            showsDashboardAddPicker.toggle()
                        }
                    case .habits:
                        shell.quickAddTarget = .habit
                    case .tasks:
                        shell.quickAddTarget = .task
                    case .finance:
                        shell.quickAddTarget = .finance
                    case .sleep:
                        shell.quickAddTarget = .sleep
                    case .goals:
                        shell.quickAddTarget = .goal
                    }
                }
            }
        )
    }

    @Environment(\.layoutDirection) private var appLayoutDirection

    private var content: some View {
        let primary = theme.primaryIOSSections
        let overflow = theme.overflowIOSSections
        let resolvedOverflow = overflow.contains(activeOverflowSection) ? activeOverflowSection : (overflow.first ?? .sleep)
        let isOverflowActive = overflow.contains(router.section)

        return TabView(selection: iosTabSelection) {
            ForEach(primary) { section in
                Tab(value: IOSTab.section(section)) {
                    NavigationStack {
                        AppSectionView(section: section)
                    }
                    .environment(\.layoutDirection, appLayoutDirection)
                } label: {
                    Label(section.title, systemImage: section.systemImage)
                }
                .badge(tabBadge(for: section))
            }

            Tab(value: IOSTab.more) {
                NavigationStack {
                    AppSectionView(section: isOverflowActive ? router.section : resolvedOverflow)
                }
                .environment(\.layoutDirection, appLayoutDirection)
            } label: {
                Label(
                    isOverflowActive ? router.section.title : "المزيد",
                    systemImage: isOverflowActive ? router.section.systemImage : "ellipsis"
                )
            }

            if #available(iOS 27.0, *) {
                Tab("إضافة", systemImage: showsDashboardAddPicker ? "xmark" : "plus", value: IOSTab.add, role: .prominent) {
                    Color.clear
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .tabViewStyle(.automatic)
        .modifier(MinimizingTabBar())
        .overlay(alignment: .top) {
            globalPageIsland
                .environment(\.layoutDirection, appLayoutDirection)
                .allowsHitTesting(false)
        }
        .overlay {
            if showsMoreTray {
                MoreSectionsTray(
                    sections: overflow,
                    activeSection: router.section,
                    onSelectSection: { section in
                        activeOverflowSection = section
                        router.select(section)
                        withAnimation(.snappy(duration: 0.2)) {
                            showsMoreTray = false
                        }
                    },
                    onOpenSettings: {
                        withAnimation(.snappy(duration: 0.2)) {
                            showsMoreTray = false
                        }
                        shell.showsSettings = true
                    },
                    onDismiss: {
                        withAnimation(.snappy(duration: 0.2)) {
                            showsMoreTray = false
                        }
                    }
                )
                .environment(\.layoutDirection, appLayoutDirection)
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
                .zIndex(9)
            }
        }
        .overlay {
            if showsDashboardAddPicker {
                QuickComposerOverlay(
                    onChoose: { choice, title in handleComposerChoice(choice, title: title) },
                    onDismiss: { showsDashboardAddPicker = false }
                )
                .environment(\.layoutDirection, appLayoutDirection)
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .sheet(item: quickAddBinding, onDismiss: { shell.quickAddTitle = "" }) { target in
            Group {
                switch target {
                case .habit: AddEditHabitView(initialTitle: shell.quickAddTitle)
                case .task: AddEditTaskView(initialTitle: shell.quickAddTitle)
                case .finance: FinanceQuickEntryView(initialText: shell.quickAddTitle)
                case .sleep: SleepLogEditorView()
                case .goal: GoalEditorView(initialTitle: shell.quickAddTitle)
                }
            }
            .appSheetPresentation()
        }
    }

    // MARK: Global page island (layered above every page)

    private var globalPageIsland: some View {
        let habitProgress = habits.dailyProgress()
        let taskProgress = tasks.progress()
        let total = habitProgress.total + taskProgress.total
        let done = habitProgress.done + taskProgress.done
        let fraction = total == 0 ? 0 : Double(done) / Double(total)
        let tint: Color = (total > 0 && done == total) ? AppColors.emerald : AppColors.accent

        return HStack(spacing: 8) {
            Image(systemName: router.section.systemImage)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.16), in: Circle())

            Text(router.section.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
                .contentTransition(.opacity)

            if total > 0 {
                ZStack {
                    Circle()
                        .stroke(tint.opacity(0.22), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 20, height: 20)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .frame(height: 42)
        .modifier(AppGlassSurface(shape: Capsule()))
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: router.section)
        .animation(.snappy, value: fraction)
        .accessibilityHidden(true)
    }

    // MARK: Glass composer

    private func handleComposerChoice(_ choice: QuickComposerChoice, title: String) {
        switch choice {
        case .quickTask:
            guard !title.isEmpty else { return }
            showsDashboardAddPicker = false
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                context.insert(DailyTask(title: title, day: .now))
                try? context.save()
            }
        case .task:
            queueQuickAdd(.task, title: title)
        case .habit:
            queueQuickAdd(.habit, title: title)
        case .finance:
            queueQuickAdd(.finance, title: title)
        case .sleep:
            queueQuickAdd(.sleep, title: title)
        case .goal:
            queueQuickAdd(.goal, title: title)
        }
    }

    private func queueQuickAdd(_ target: QuickAddTarget, title: String) {
        shell.quickAddTitle = title
        showsDashboardAddPicker = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            shell.quickAddTarget = target
        }
    }

    private func tabBadge(for section: AppSection) -> Int {
        switch section {
        case .dashboard:
            return 0
        case .habits:
            return habits.filter { $0.isScheduled() && !$0.isCompleted() }.count
        case .tasks:
            return tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }.count
        case .finance:
            return 0
        case .sleep:
            return 0
        case .goals:
            return 0
        }
    }
    #endif

    // MARK: - Mac (Compact, Adaptive Sidebar Workspace)

    #if os(macOS)
    private var content: some View {
        NavigationSplitView {
            List(selection: sidebarSelection) {
                Section("مساحة العمل") {
                    ForEach(theme.sectionOrder) { section in
                        let isSelected = router.section == section
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: section.systemImage)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(isSelected ? AppColors.accent : AppColors.secondaryText)
                                .frame(width: 20)

                            Text(section.title)
                                .font(.body.weight(isSelected ? .semibold : .regular))
                                .lineLimit(1)

                            Spacer(minLength: 0)

                            if let badge = sidebarBadge(for: section) {
                                Text("\(badge)")
                                    .font(.caption2.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(isSelected ? AppColors.accent : AppColors.secondaryText)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        (isSelected ? AppColors.accent.opacity(0.14) : AppColors.secondarySurface),
                                        in: Capsule()
                                    )
                            }
                        }
                        .padding(.vertical, 3)
                        .tag(section)
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 210, max: 240)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    Button {
                        shell.showsSettings = true
                    } label: {
                        HStack(spacing: AppSpacing.sm) {
                            Image(systemName: "gearshape")
                                .foregroundStyle(AppColors.secondaryText)
                            Text("الإعدادات")
                                .font(.subheadline)
                            Spacer()
                            Text("⌘,")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        } detail: {
            NavigationStack {
                AppSectionView(section: router.section)
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var sidebarSelection: Binding<AppSection?> {
        Binding(
            get: { router.section },
            set: { if let newValue = $0 { router.select(newValue) } }
        )
    }

    private func sidebarBadge(for section: AppSection) -> Int? {
        switch section {
        case .dashboard:
            return nil
        case .habits:
            let pending = habits.filter { $0.isScheduled() && !$0.isCompleted() }.count
            return pending > 0 ? pending : nil
        case .tasks:
            let pending = tasks.filter { !$0.isDone && ($0.isDue() || $0.isOverdue()) }.count
            return pending > 0 ? pending : nil
        case .finance:
            return nil
        case .sleep:
            return nil
        case .goals:
            let active = goals.filter { !$0.isCompleted }.count
            return active > 0 ? active : nil
        }
    }
    #endif

    private var selection: Binding<AppSection> {
        Binding(
            get: { router.section },
            set: { router.select($0) }
        )
    }
}

#Preview {
    AppRootView()
        .environment(AppRouter())
        .environment(AppShell())
        .environment(AppTheme.preview())
        .modelContainer(AppModelContainer.make(inMemory: true))
}

#if os(iOS)
/// يطوي شريط التبويب أثناء التمرير على iOS 26+ لتوسيع مساحة المحتوى.
private struct MinimizingTabBar: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}



// MARK: - Glass surface + quick composer

struct AppGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    var tint: Color? = nil

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                content.glassEffect(.regular.tint(tint.opacity(0.28)).interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background {
                    if let tint {
                        shape.fill(tint.opacity(0.14))
                    }
                }
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                }
        }
    }
}

enum QuickComposerChoice: CaseIterable, Identifiable {
    case quickTask, task, habit, finance, sleep, goal

    var id: Self { self }

    var systemImage: String {
        switch self {
        case .quickTask: "bolt.fill"
        case .task: "checklist"
        case .habit: "repeat"
        case .finance: "banknote.fill"
        case .sleep: "moon.stars.fill"
        case .goal: "target"
        }
    }

    var title: String {
        switch self {
        case .quickTask: "سريعة"
        case .task: "مهمة"
        case .habit: "عادة"
        case .finance: "مالية"
        case .sleep: "نوم"
        case .goal: "هدف"
        }
    }

    var tint: Color {
        switch self {
        case .quickTask: AppColors.luminousAmber
        case .task: AppColors.electricIndigo
        case .habit: AppColors.brightTeal
        case .finance: AppColors.financeSage
        case .sleep: AppColors.sleepIndigo
        case .goal: AppColors.goalPlum
        }
    }
}



/// قائمة «المزيد» الزجاجية المدمجة فوق كبسولة التبويبات اليسرى دون تغطية زر الإضافة.
private struct MoreSectionsTray: View {
    let sections: [AppSection]
    let activeSection: AppSection
    let onSelectSection: (AppSection) -> Void
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.opacity(0.08)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(spacing: 10) {
                HStack {
                    Text("المزيد")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Button("تعديل", action: onOpenSettings)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppColors.accent)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 6)

                HStack(spacing: 6) {
                    ForEach(sections) { section in
                        overflowItem(
                            title: section.title,
                            systemImage: section.systemImage,
                            tint: tint(for: section),
                            isSelected: activeSection == section
                        ) {
                            onSelectSection(section)
                        }
                    }

                    overflowItem(
                        title: "الإعدادات",
                        systemImage: "gearshape.fill",
                        tint: AppColors.accent,
                        isSelected: false,
                        action: onOpenSettings
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .modifier(AppGlassSurface(shape: RoundedRectangle(cornerRadius: 28, style: .continuous)))
            .environment(\.layoutDirection, layoutDirection)
            .padding(.leading, 14)
            .padding(.trailing, 82)
            .padding(.bottom, 74)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func tint(for section: AppSection) -> Color {
        switch section {
        case .dashboard: AppColors.accent
        case .tasks: AppColors.electricIndigo
        case .habits: AppColors.brightTeal
        case .finance: AppColors.financeSage
        case .sleep: AppColors.sleepIndigo
        case .goals: AppColors.goalPlum
        }
    }

    private func overflowItem(
        title: String,
        systemImage: String,
        tint: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : tint)
                    .frame(width: 40, height: 40)
                    .background(
                        isSelected ? tint : tint.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )

                Text(title)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? tint : .primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// بطاقة كتابة زجاجية فوق الكيبورد: اكتب الاسم ثم اختر النوع من الأقراص الصغيرة.
struct QuickComposerOverlay: View {
    let onChoose: (QuickComposerChoice, String) -> Void
    let onDismiss: () -> Void

    @State private var title = ""
    @FocusState private var focused: Bool

    private var trimmed: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture {
                    focused = false
                    onDismiss()
                }

            card
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(120))
            focused = true
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("اكتب الاسم ثم اختر النوع", text: $title, axis: .vertical)
                .font(.title3.weight(.medium))
                .lineLimit(1...4)
                .focused($focused)
                .submitLabel(.done)
                .padding(.top, 4)

            ViewThatFits(in: .horizontal) {
                pillsRow
                ScrollView(.horizontal, showsIndicators: false) {
                    pillsRow
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(AppGlassSurface(shape: RoundedRectangle(cornerRadius: 28, style: .continuous)))
    }

    private var pillsRow: some View {
        HStack(spacing: 6) {
            ForEach(QuickComposerChoice.allCases) { choice in
                pill(choice)
            }
        }
    }

    private func pill(_ choice: QuickComposerChoice) -> some View {
        let disabled = choice == .quickTask && trimmed.isEmpty

        return Button {
            focused = false
            onChoose(choice, trimmed)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: choice.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(choice.tint)
                Text(choice.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(choice.tint.opacity(0.14), in: Capsule())
            .overlay {
                Capsule().strokeBorder(choice.tint.opacity(0.32), lineWidth: 1)
            }
            .opacity(disabled ? 0.4 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(choice == .quickTask ? "مهمة سريعة تُحفظ فوراً" : choice.title)
    }
}
#endif
