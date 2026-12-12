import SwiftUI

/// التبويب الثاني على iPhone («التخطيط»): يجمع المخطط اليومي، المهام، والتقويم الموحد
/// في مساحة واحدة مترابطة دون الحاجة لقوائم منبثقة.
struct PlanWorkspaceHubView: View {
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme

    private var activeTab: Binding<PlanWorkspaceTab> {
        Binding(
            get: { shell.selectedPlanTab },
            set: { shell.selectedPlanTab = $0 }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(AppLanguage.current() == .english ? "Planning Mode" : "وضع التخطيط", selection: activeTab) {
                ForEach(PlanWorkspaceTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .background(AppColors.screenBackground)

            switch shell.selectedPlanTab {
            case .timeline:
                DailyPlannerView(
                    initialMode: .timeline,
                    showsModePicker: false,
                    showsCloseButton: false,
                    onOpenTimeline: {
                        withAnimation(.snappy) { shell.selectedPlanTab = .timeline }
                    }
                )
                .id("plan-timeline")
            case .tasks:
                NavigationStack {
                    DailyTasksView()
                }
            case .intentions:
                NavigationStack {
                    IntentionsInboxView()
                }
            case .calendar:
                DailyPlannerView(
                    initialMode: .calendar,
                    showsModePicker: false,
                    showsCloseButton: false,
                    onOpenTimeline: {
                        withAnimation(.snappy) { shell.selectedPlanTab = .timeline }
                    }
                )
                .id("plan-calendar")
            }
        }
        .appScreenBackground()
    }
}
