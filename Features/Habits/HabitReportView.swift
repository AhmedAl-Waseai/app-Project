import SwiftUI
import SwiftData
import UniformTypeIdentifiers

private enum ReportExportFormat {
    case pdf
    case csv

    var contentType: UTType {
        switch self {
        case .pdf: .pdf
        case .csv: .commaSeparatedText
        }
    }
}

private enum UnifiedReportDomain: String, CaseIterable, Identifiable {
    case habits = "العادات"
    case finance = "المال"
    case sleep = "النوم"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .habits: "repeat"
        case .finance: "banknote.fill"
        case .sleep: "moon.stars.fill"
        }
    }
}

struct HabitReportView: View {
    let habits: [Habit]
    let groups: [ItemGroup]

    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme

    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query(sort: \FinanceCategory.sortOrder) private var categories: [FinanceCategory]
    @Query private var dayStatuses: [FinanceDayStatus]
    @Query private var budgets: [FinanceBudget]
    @Query(sort: \FinanceObligation.dueDate) private var obligations: [FinanceObligation]
    @Query private var accounts: [FinanceAccount]
    @Query(sort: \SleepLog.wakeTime, order: .reverse) private var sleepLogs: [SleepLog]
    @Query private var sleepSchedules: [SleepSchedule]

    @State private var domain: UnifiedReportDomain = .habits
    @State private var showsFullFinanceReport = false
    @State private var sleepRangeDays = 7
    @State private var exportDocument: ReportExportDocument?
    @State private var exportType: UTType = .pdf
    @State private var showsExporter = false
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                #if os(iOS)
                iPhoneReportHeader
                #endif
                domainSwitcher
                switch domain {
                case .habits:
                    HabitReportContent(habits: habits, groups: groups)
                case .finance:
                    UnifiedFinanceReportTab(
                        transactions: transactions,
                        categories: categories,
                        dayStatuses: dayStatuses,
                        budgets: budgets,
                        obligations: obligations,
                        accounts: accounts,
                        onOpenFullReport: { showsFullFinanceReport = true }
                    )
                case .sleep:
                    UnifiedSleepReportTab(
                        logs: sleepLogs,
                        schedules: sleepSchedules,
                        rangeDays: $sleepRangeDays
                    )
                }
            }
            .sheet(isPresented: $showsFullFinanceReport) {
                FinanceMonthlyReportView()
                    .appSheetPresentation()
            }
            .appScreenBackground()
            #if os(macOS)
            .navigationTitle("تقرير الإنجاز")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if let shareImage = renderedShareImage() {
                        ShareLink(
                            item: shareImage,
                            preview: SharePreview("إنجازي في Personal OS", image: shareImage)
                        ) {
                            Label("مشاركة الإنجاز", systemImage: "square.and.arrow.up.circle")
                        }
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            export(.pdf)
                        } label: {
                            Label("تصدير PDF", systemImage: "doc.richtext")
                        }

                        Button {
                            export(.csv)
                        } label: {
                            Label("تصدير CSV", systemImage: "tablecells")
                        }
                    } label: {
                        Label("تصدير", systemImage: "square.and.arrow.up")
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
            #else
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .fileExporter(
            isPresented: $showsExporter,
            document: exportDocument,
            contentType: exportType,
            defaultFilename: "تقرير-الإنجاز"
        ) { result in
            if case .failure(let error) = result {
                exportError = error.localizedDescription
            }
        }
        .alert(
            "تعذّر التصدير",
            isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )
        ) {
            Button("حسناً", role: .cancel) {}
        } message: {
            Text(exportError ?? "حدث خطأ غير متوقع.")
        }
        #if os(macOS)
        .frame(minWidth: 920, minHeight: 720)
        #endif
    }

    private func export(_ format: ReportExportFormat) {
        let data: Data?

        switch format {
        case .pdf:
            data = ReportExporter.pdfData(habits: habits, groups: groups)
        case .csv:
            data = ReportExporter.csvData(habits: habits, groups: groups)
        }

        guard let data else {
            exportError = "لم نتمكن من إنشاء الملف. حاول مرة أخرى."
            return
        }

        exportDocument = ReportExportDocument(data: data)
        exportType = format.contentType
        showsExporter = true
    }

    private var domainSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(UnifiedReportDomain.allCases) { item in
                let isSelected = domain == item
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        domain = item
                    }
                } label: {
                    Label(item.rawValue, systemImage: item.icon)
                        .font(.caption.weight(isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Color.primary : AppColors.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(theme.colorIdentity.accent.opacity(colorScheme == .dark ? 0.24 : 0.14))
                                    .overlay {
                                        Capsule()
                                            .strokeBorder(theme.colorIdentity.accent.opacity(0.65), lineWidth: 1)
                                    }
                                    .shadow(color: theme.colorIdentity.accent.opacity(0.32), radius: 6, y: 1)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05),
            in: Capsule()
        )
        .overlay {
            Capsule()
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.bottom, AppSpacing.xs)
        .frame(maxWidth: 780)
    }

    #if os(iOS)
    private var iPhoneReportHeader: some View {
        HStack(spacing: AppSpacing.sm) {
            Text("مركز التقارير")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.primary)

            Spacer()

            HStack(spacing: 12) {
                Menu {
                    Button {
                        export(.pdf)
                    } label: {
                        Label("تصدير PDF", systemImage: "doc.richtext")
                    }

                    Button {
                        export(.csv)
                    } label: {
                        Label("تصدير CSV", systemImage: "tablecells")
                    }
                } label: {
                    ZStack {
                        Circle()
                            .stroke(
                                AngularGradient(
                                    colors: theme.colorIdentity.rainbowProgressColors,
                                    center: .center
                                ),
                                lineWidth: 2
                            )
                            .frame(width: 28, height: 28)
                            .shadow(color: theme.colorIdentity.accent.opacity(0.35), radius: 4)

                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.primary)
                    }
                }

                if let shareImage = renderedShareImage() {
                    ShareLink(
                        item: shareImage,
                        preview: SharePreview("إنجازي في Personal OS", image: shareImage)
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.primary)
                    }
                }

                Button {
                    dismiss()
                } label: {
                    Text("تم")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(theme.colorIdentity.softTintText)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05),
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .strokeBorder(AppColors.cardStroke, lineWidth: 1)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xs)
    }
    #endif
}

struct HabitReportContent: View {
    let habits: [Habit]
    let groups: [ItemGroup]

    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @State private var tab: ReportTab = .analytics

    private enum ReportTab: String, CaseIterable, Identifiable {
        case analytics = "التحليلات"
        case calendar = "التقويم والنظرة السنوية"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.md) {
                HStack(spacing: 4) {
                    ForEach(ReportTab.allCases) { item in
                        let isSelected = tab == item
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                tab = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? Color.white : AppColors.secondaryText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background {
                                    if isSelected {
                                        Capsule()
                                            .fill(
                                                LinearGradient(
                                                    colors: [theme.colorIdentity.accent, theme.colorIdentity.secondaryAccent],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .shadow(color: theme.colorIdentity.accent.opacity(0.4), radius: 8, y: 2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(
                    colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05),
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(AppColors.cardStroke, lineWidth: 1)
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.top, AppSpacing.sm)
                .frame(maxWidth: 780)

                if tab == .analytics {
                    HabitReportBody(habits: habits, groups: groups)
                } else {
                    HabitCalendarOverviewView(habits: habits)
                }
            }
        }
        .appScreenBackground()
    }
}

struct HabitReportBody: View {
    let habits: [Habit]
    let groups: [ItemGroup]

    @Environment(AppTheme.self) private var theme
    @State private var expandedGroups: Set<String> = []

    private var report: HabitReport {
        habits.report(groups: groups)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            summaryCard
            if !report.allItems.isEmpty {
                bentoHabitsGrid
            }
            #if os(macOS)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: AppSpacing.lg, alignment: .top), GridItem(.flexible(), spacing: AppSpacing.lg, alignment: .top)], spacing: AppSpacing.lg) {
                trendCard
                weekdayCard
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: AppSpacing.lg, alignment: .top), GridItem(.flexible(), spacing: AppSpacing.lg, alignment: .top)], spacing: AppSpacing.lg) {
                hierarchyCard
                heatmapCard
            }
            #else
            trendCard
            weekdayCard
            hierarchyCard
            heatmapCard
            #endif
            smartAlertsCard
            if !report.insights.isEmpty {
                insightsCard
            }
        }
        #if os(macOS)
        .appScreenContent(maxWidth: .infinity)
        #else
        .appScreenContent(maxWidth: 780)
        #endif
        .onAppear {
            guard expandedGroups.isEmpty else { return }
            expandedGroups = Set(report.groups.prefix(1).map(\.id))
        }
    }

    // MARK: - Summary

    private var summaryCard: some View {
        let weekly = report.last7
        let percent = Int((weekly.fraction * 100).rounded())
        let ringProgress = max(weekly.fraction, 0.04)

        return AtmosphericGlowCard(glowColor: theme.colorIdentity.accent, glowAlignment: .topLeading) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ملخص الأسبوع")
                            .font(AppTypography.sectionTitle)
                        Text("\(ArabicCount.habits(report.totalHabits)) • آخر ٧ أيام")
                            .font(.subheadline)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Spacer()

                    if let delta = report.weeklyDelta {
                        let deltaPct = Int((abs(delta) * 100).rounded())
                        DeadlinePill(
                            text: deltaPct == 0 ? "ثابت" : "\(deltaPct)٪",
                            systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right",
                            tone: delta >= 0 ? .completed : .overdue
                        )
                    }
                }

                HStack(spacing: AppSpacing.lg) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.10), lineWidth: 11)

                        Circle()
                            .trim(from: 0, to: ringProgress)
                            .stroke(
                                AngularGradient(
                                    colors: theme.colorIdentity.rainbowProgressColors,
                                    center: .center,
                                    startAngle: .degrees(-90),
                                    endAngle: .degrees(270)
                                ),
                                style: StrokeStyle(lineWidth: 11, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .shadow(color: theme.colorIdentity.accent.opacity(0.4), radius: 8)

                        VStack(spacing: 2) {
                            Text("\(percent)٪")
                                .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                            Text("\(weekly.done)/\(weekly.total)")
                                .font(.caption2.monospacedDigit().weight(.medium))
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                    .frame(width: 108, height: 108)

                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        statLine(title: "اليوم", value: "\(report.today.done) من \(report.today.total)", icon: "sun.max.fill", tint: AppColors.luminousAmber)
                        statLine(title: "سلسلة حالية", value: report.bestStreak == 0 ? "—" : ArabicCount.streakDays(report.bestStreak), icon: "flame.fill", tint: AppColors.emberCoral)
                        statLine(title: "أقوى يوم", value: report.bestWeekday.map { Weekday.fullName($0.weekday) } ?? "—", icon: "star.fill", tint: AppColors.emerald)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func statLine(title: String, value: String, icon: String, tint: Color) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(tint.opacity(0.14), in: Circle())

            Text(title)
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            Spacer()

            Text(value)
                .font(.caption.weight(.semibold).monospacedDigit())
        }
    }

    // MARK: - Line Charts inside Bento Cards

    private var trendCard: some View {
        let ordered = Array(report.weeks.reversed())
        let points = ordered.map { ReportLineChart.Point(label: $0.label, value: $0.fraction) }

        return AtmosphericGlowCard(glowColor: AppColors.electricIndigo, glowAlignment: .topTrailing) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Label("الاتجاه الأسبوعي", systemImage: "chart.xyaxis.line")
                    .font(AppTypography.rowTitle)
                ReportLineChart(
                    points: points,
                    gradientColors: [AppColors.brightTeal, Color.cyan, AppColors.electricIndigo, AppColors.goalPlum]
                )
                .frame(height: 145)
            }
        }
    }

    private var weekdayCard: some View {
        let points = report.weekdayAverages.map {
            ReportLineChart.Point(label: Weekday.shortName($0.weekday), value: $0.average)
        }

        return AtmosphericGlowCard(glowColor: AppColors.emerald, glowAlignment: .topTrailing) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Label("أداؤك حسب أيام الأسبوع", systemImage: "calendar")
                    .font(AppTypography.rowTitle)
                ReportLineChart(
                    points: points,
                    gradientColors: [AppColors.emerald, theme.colorIdentity.accent, AppColors.luminousAmber, AppColors.emberCoral]
                )
                .frame(height: 135)
            }
        }
    }

    // MARK: - Hierarchy

    private var hierarchyCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack {
                Label("التفصيل الهرمي", systemImage: "list.bullet.indent")
                    .font(AppTypography.rowTitle)
                Spacer()
                if !report.groups.isEmpty {
                    Button(allExpanded ? "طي الكل" : "توسيع الكل") {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            expandedGroups = allExpanded ? [] : Set(report.groups.map(\.id))
                        }
                    }
                    .font(.caption.weight(.semibold))
                }
            }

            if report.groups.isEmpty {
                Text("لا توجد عادات بعد.")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
            } else {
                ForEach(report.groups) { group in
                    groupRow(group)
                }
            }
        }
        .appCard()
    }

    private var allExpanded: Bool {
        !report.groups.isEmpty && expandedGroups.count >= report.groups.count
    }

    private func groupRow(_ group: HabitGroupReport) -> some View {
        let isExpanded = expandedGroups.contains(group.id)
        let color = AppPalette(rawValue: group.colorName)?.color ?? AppColors.accent
        let percent = Int((group.fraction * 100).rounded())

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    if isExpanded {
                        expandedGroups.remove(group.id)
                    } else {
                        expandedGroups.insert(group.id)
                    }
                }
            } label: {
                HStack(spacing: AppSpacing.sm) {
                    IconTile(systemImage: group.icon, tint: color, size: 32, iconFont: .subheadline, backgroundOpacity: 0.14)
                    Text(group.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(percent)٪")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(color)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            ProgressBar(fraction: group.fraction, tint: color, height: 7)

            if isExpanded {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    ForEach(group.items) { item in
                        HStack {
                            Image(systemName: item.icon)
                                .font(.caption)
                                .foregroundStyle(color)
                                .frame(width: 20)
                            Text(item.name)
                                .font(.caption)
                            Spacer()
                            Text("\(Int((item.rate30 * 100).rounded()))٪")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                }
                .padding(.leading, AppSpacing.md)
            }
        }
        .padding(.vertical, AppSpacing.xs)
    }

    // MARK: - Heatmap

    private var heatmapCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Label("خريطة الالتزام — ١٢ أسبوعاً", systemImage: "square.grid.3x3.fill")
                .font(AppTypography.rowTitle)

            HStack {
                Spacer(minLength: 0)
                ActivitySquaresGrid(squares: report.squares, size: 14)
                Spacer(minLength: 0)
            }
        }
        .appCard()
    }

    private var bentoHabitsGrid: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("أداء العادات", systemImage: "square.grid.2x2.fill")
                .font(AppTypography.rowTitle)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                ForEach(report.allItems.prefix(6)) { item in
                    let itemColor = HabitColor(rawValue: item.colorName)?.color ?? AppColors.accent
                    let pct = Int((item.rate30 * 100).rounded())
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        HStack(spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(itemColor)
                            Text(item.name)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }

                        HStack(alignment: .firstTextBaseline) {
                            Text("\(item.last30.done)")
                                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                            Text("/\(item.last30.total)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(AppColors.secondaryText)
                            Spacer()
                            Text("\(pct)٪")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundStyle(item.rate30 >= 0.7 ? AppColors.emerald : itemColor)
                        }

                        HStack(alignment: .bottom, spacing: 5) {
                            ForEach(item.days) { d in
                                Capsule()
                                    .fill(d.state == .done ? itemColor : (d.state == .missed ? AppColors.crimson.opacity(0.25) : AppColors.secondarySurface))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: d.state == .done ? 22 : (d.state == .off ? 6 : 12))
                            }
                        }
                        .frame(height: 24, alignment: .bottom)
                    }
                    .padding(12)
                    .appGroupedContainer()
                }
            }
        }
    }

    @ViewBuilder
    private var smartAlertsCard: some View {
        let atRisk = HabitSmartEngine.habitsAtRisk(from: habits)
        let conflicts = HabitSmartEngine.reminderConflicts(in: habits)

        if !atRisk.isEmpty || !conflicts.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Label("تنبيهات ذكية", systemImage: "brain.head.profile")
                    .font(AppTypography.rowTitle)

                ForEach(atRisk.prefix(3)) { item in
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: item.icon)
                            .font(.caption)
                            .foregroundStyle(AppColors.luminousAmber)
                            .frame(width: 24, height: 24)
                            .background(AppColors.luminousAmber.opacity(0.14), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                            Text(item.reason)
                                .font(.caption2)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        Spacer()
                    }
                }

                ForEach(conflicts.prefix(2)) { conflict in
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "bell.badge.waveform")
                            .font(.caption)
                            .foregroundStyle(AppColors.electricIndigo)
                            .frame(width: 24, height: 24)
                            .background(AppColors.electricIndigo.opacity(0.14), in: Circle())
                        Text("تداخل تذكير: «\(conflict.firstHabitName)» و«\(conflict.secondHabitName)» بفارق \(conflict.gapMinutes) د")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        Spacer()
                    }
                }
            }
            .appCard()
        }
    }

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("رؤى سريعة", systemImage: "sparkles")
                .font(AppTypography.rowTitle)

            ForEach(Array(report.insights.enumerated()), id: \.offset) { _, insight in
                Text("• \(insight)")
                    .font(.subheadline)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
        .appCard()
    }
}

private struct ReportLineChart: View {
    struct Point: Identifiable {
        let id = UUID()
        let label: String
        let value: Double
    }

    let points: [Point]
    var gradientColors: [Color]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: AppSpacing.xs) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let gridColor = Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.08)

                ZStack {
                    ForEach([0.0, 0.5, 1.0], id: \.self) { level in
                        let y = h * (1 - level)
                        Path { path in
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: w, y: y))
                        }
                        .stroke(gridColor, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))
                    }

                    if points.count >= 2 {
                        let coords = points.enumerated().map { idx, pt in
                            CGPoint(
                                x: w * CGFloat(idx) / CGFloat(points.count - 1),
                                y: h * (1 - min(max(pt.value, 0), 1))
                            )
                        }

                        Path { path in
                            path.move(to: CGPoint(x: coords[0].x, y: h))
                            path.addLine(to: coords[0])
                            for coord in coords.dropFirst() {
                                path.addLine(to: coord)
                            }
                            if let last = coords.last {
                                path.addLine(to: CGPoint(x: last.x, y: h))
                            }
                            path.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [
                                    (gradientColors.first ?? AppColors.accent).opacity(0.24),
                                    (gradientColors.last ?? AppColors.accent).opacity(0.02)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        Path { path in
                            path.move(to: coords[0])
                            for coord in coords.dropFirst() {
                                path.addLine(to: coord)
                            }
                        }
                        .stroke(
                            LinearGradient(
                                colors: gradientColors,
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: (gradientColors.last ?? AppColors.accent).opacity(0.42), radius: 7)

                        ForEach(Array(coords.enumerated()), id: \.offset) { idx, coord in
                            let dotColor = gradientColors[idx % max(gradientColors.count, 1)]
                            Circle()
                                .fill(AppColors.cardBackground)
                                .frame(width: 9, height: 9)
                                .overlay {
                                    Circle()
                                        .stroke(dotColor, lineWidth: 2.2)
                                }
                                .shadow(color: dotColor.opacity(0.5), radius: 3)
                                .position(coord)
                        }
                    } else {
                        Text("لا بيانات كافية للعرض بعد")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }

            HStack {
                ForEach(points) { point in
                    Text(point.label)
                        .font(.caption2)
                        .foregroundStyle(AppColors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - Shareable Achievement Card

private extension HabitReportView {
    @MainActor
    func renderedShareImage() -> Image? {
        let report = habits.report(groups: groups)
        let card = ShareableAchievementCard(report: report)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        #if os(iOS)
        if let uiImage = renderer.uiImage {
            return Image(uiImage: uiImage)
        }
        #elseif os(macOS)
        if let nsImage = renderer.nsImage {
            return Image(nsImage: nsImage)
        }
        #endif
        return nil
    }
}

private struct ShareableAchievementCard: View {
    let report: HabitReport

    var body: some View {
        let percent = Int((report.last7.fraction * 100).rounded())

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Personal OS")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.accent)
                    Text("تقرير الالتزام الأسبوعي")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                }
                Spacer()
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(AppColors.emerald)
            }

            HStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(AppColors.emerald.opacity(0.18), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: report.last7.fraction)
                        .stroke(AppColors.emerald, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(percent)٪")
                        .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                }
                .frame(width: 92, height: 92)

                VStack(alignment: .leading, spacing: 8) {
                    Label("التزام الأسبوع: \(report.last7.done) من \(report.last7.total)", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                    Label("أفضل سلسلة: \(ArabicCount.streakDays(report.bestStreak))", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                    Label("عدد العادات: \(ArabicCount.habits(report.totalHabits))", systemImage: "repeat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(Date.now, format: .dateTime.day().month(.wide).year().locale(AppLocale.arabic))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 380)
        .background(AppColors.cardBackground)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - Unified Reports Hub: Finance & Sleep Tabs

private struct UnifiedFinanceReportTab: View {
    let transactions: [FinanceTransaction]
    let categories: [FinanceCategory]
    let dayStatuses: [FinanceDayStatus]
    let budgets: [FinanceBudget]
    let obligations: [FinanceObligation]
    let accounts: [FinanceAccount]
    let onOpenFullReport: () -> Void

    @Environment(AppTheme.self) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppSettingsKeys.financeIncomePattern) private var patternRaw = IncomePattern.variableDaily.rawValue

    private var currentMonth: FinanceMonthKey { FinanceMonthKey.from(date: .now) }
    private var pattern: IncomePattern { IncomePattern(rawValue: patternRaw) ?? .variableDaily }

    private var summary: MonthlyFinancialSummary {
        let savingsIDs = Set(accounts.filter { $0.kind == .savings }.map(\.id))
        return FinanceAnalyticsEngine.summarizeMonth(
            currentMonth,
            transactions: transactions.map(\.snapshot),
            categories: categories.map(\.snapshot),
            dayStatuses: dayStatuses.map(\.snapshot),
            budgets: budgets.map(\.snapshot),
            obligations: obligations.map(\.snapshot),
            savingsAccountIDs: savingsIDs,
            incomePattern: pattern
        )
    }

    private var balanceRatio: Double {
        guard summary.confirmedIncome > 0 else { return 0 }
        return min(max(summary.netCashFlow / summary.confirmedIncome, 0), 1)
    }

    var body: some View {
        let isSurplus = summary.netCashFlow >= 0
        let heroTint = isSurplus ? AppColors.emerald : AppColors.crimson

        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                AtmosphericGlowCard(glowColor: heroTint, glowAlignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentMonth.displayTitle())
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppColors.secondaryText)
                                Text("تقرير المال الشهري")
                                    .font(AppTypography.sectionTitle)
                            }
                            Spacer()
                            Button(action: onOpenFullReport) {
                                Label("التقرير الكامل", systemImage: "arrow.up.left.square")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(theme.colorIdentity.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .stroke(Color.primary.opacity(0.10), lineWidth: 10)
                                Circle()
                                    .trim(from: 0, to: max(balanceRatio, 0.06))
                                    .stroke(
                                        AngularGradient(
                                            colors: isSurplus
                                                ? [AppColors.emerald, AppColors.brightTeal, AppColors.emerald]
                                                : [AppColors.crimson, AppColors.emberCoral, AppColors.crimson],
                                            center: .center
                                        ),
                                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                Text("\(Int((balanceRatio * 100).rounded()))٪")
                                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                            }
                            .frame(width: 86, height: 86)

                            VStack(alignment: .leading, spacing: 6) {
                                Text("صافي التدفق: \(FinanceAnalyticsEngine.formattedAmount(summary.netCashFlow))")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(heroTint)
                                Text("الدخل المؤكد: \(FinanceAnalyticsEngine.formattedAmount(summary.confirmedIncome))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppColors.emerald)
                                Text("المصروفات: \(FinanceAnalyticsEngine.formattedAmount(summary.totalExpenses))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(AppColors.crimson)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "أعلى فئات الإنفاق", systemImage: "chart.pie.fill", tint: AppColors.electricIndigo)
                    if summary.expensesByCategory.isEmpty {
                        Text("لا توجد مصروفات مسجلة لهذا الشهر بعد.")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    } else {
                        ForEach(summary.expensesByCategory.prefix(5)) { item in
                            HStack {
                                Label(item.categoryName, systemImage: item.icon)
                                    .font(.subheadline)
                                Spacer()
                                Text(FinanceAnalyticsEngine.formattedAmount(item.totalAmount))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                            }
                            ProgressBar(fraction: min(1.0, item.sharePercent / 100.0), tint: AppColors.electricIndigo, height: 5)
                        }
                    }
                }
                .appCard()
            }
            .appScreenContent(maxWidth: 780)
        }
        .appScreenBackground()
    }
}

private struct UnifiedSleepReportTab: View {
    let logs: [SleepLog]
    let schedules: [SleepSchedule]
    @Binding var rangeDays: Int

    private var logSnapshots: [SleepLogSnapshot] { logs.map(\.snapshot) }
    private var scheduleSnapshots: [SleepScheduleSnapshot] { schedules.map(\.snapshot) }
    private var summary: SleepAnalyticsSummary {
        SleepAnalyticsService.summarize(logs: logSnapshots, schedules: scheduleSnapshots)
    }
    private var insights: [SleepInsight] {
        SleepInsightsEngine.generate(logs: logSnapshots, schedules: scheduleSnapshots)
    }

    var body: some View {
        let consistency = Double(summary.overallConsistencyPercent ?? 0) / 100.0
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                AtmosphericGlowCard(glowColor: AppColors.sleepIndigo, glowAlignment: .topLeading) {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .stroke(Color.primary.opacity(0.10), lineWidth: 10)
                            Circle()
                                .trim(from: 0, to: max(consistency, 0.06))
                                .stroke(AppColors.sleepIndigo, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text(summary.overallConsistencyPercent.map { "\($0)٪" } ?? "—")
                                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                        }
                        .frame(width: 86, height: 86)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("تقرير النوم والتعافي")
                                .font(AppTypography.sectionTitle)
                            Text("المتوسط الأسبوعي: \(summary.weeklyAverageMinutes.map { SleepCalculationService.formattedDuration($0, isEnglish: false) } ?? "—")")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppColors.sleepIndigo)
                            Text("تحقيق الهدف (30 يوماً): \(summary.goalAchievementPercent.map { "\($0)٪" } ?? "—")")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                }

                SleepChartsView(logs: logSnapshots, schedules: scheduleSnapshots, rangeDays: $rangeDays)

                if !insights.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "رؤى النوم", systemImage: "sparkles", tint: AppColors.sleepIndigo)
                        ForEach(insights) { insight in
                            Text("• \(insight.title): \(insight.detail)")
                                .font(.caption)
                                .foregroundStyle(AppColors.secondaryText)
                        }
                    }
                    .appCard()
                }
            }
            .appScreenContent(maxWidth: 780)
        }
        .appScreenBackground()
    }
}

// MARK: - Phase 08: Rewards Center & Virtual Garden

struct RewardsCenterView: View {
    let summary: RewardSummary
    @AppStorage(AppSettingsKeys.virtualGardenEnabled) private var virtualGardenEnabled = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                #if os(macOS)
                GeometryReader { geo in
                    let sizeClass = MacWorkspaceSizeClass(width: geo.size.width)
                    ScrollView {
                        if sizeClass == .compact {
                            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                levelHeroCard
                                if virtualGardenEnabled { virtualGardenCard }
                                dailyMilestonesCard
                                challengesSection
                                badgesGridCard
                                personalRecordsCard
                                if !summary.history.isEmpty { historyCard }
                            }
                            .appScreenContent(maxWidth: .infinity)
                        } else {
                            HStack(alignment: .top, spacing: AppSpacing.lg) {
                                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                    levelHeroCard
                                    if virtualGardenEnabled { virtualGardenCard }
                                    dailyMilestonesCard
                                    personalRecordsCard
                                }
                                .frame(width: sizeClass == .expanded ? 360 : 300, alignment: .topLeading)

                                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                                    challengesSection
                                    badgesGridCard
                                    if !summary.history.isEmpty { historyCard }
                                }
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                            }
                            .appScreenContent(maxWidth: .infinity)
                        }
                    }
                }
                #else
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        levelHeroCard

                        if virtualGardenEnabled {
                            virtualGardenCard
                        }

                        dailyMilestonesCard
                        challengesSection
                        badgesGridCard
                        personalRecordsCard

                        if !summary.history.isEmpty {
                            historyCard
                        }
                    }
                    .appScreenContent(maxWidth: 720)
                }
                #endif
            }
            .appScreenBackground()
            .navigationTitle("المكافآت والإنجازات")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 640)
        #endif
    }

    private var levelHeroCard: some View {
        AtmosphericGlowCard(glowColor: AppColors.electricIndigo, glowAlignment: .topLeading) {
            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: summary.level.progressFraction,
                    tint: AppColors.electricIndigo,
                    lineWidth: 8,
                    centerValue: "\(summary.level.level)",
                    centerSubtitle: "المستوى"
                )
                .frame(width: 82, height: 82)

                VStack(alignment: .leading, spacing: 6) {
                    Text(summary.level.title)
                        .font(AppTypography.sectionTitle)

                    Text("\(summary.totalXP) نقطة خبرة (XP)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColors.electricIndigo)

                    ProgressBar(fraction: summary.level.progressFraction, tint: AppColors.electricIndigo, height: 6)

                    Text("متبقي \(summary.level.xpToNextLevel) نقطة للمستوى التالي")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                }
            }
        }
    }

    private var virtualGardenCard: some View {
        let stage = summary.gardenStage
        let stageFraction = Double(stage.rawValue + 1) / Double(GardenStage.allCases.count)

        return AtmosphericGlowCard(glowColor: AppColors.emerald, glowAlignment: .topTrailing) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.md) {
                    Image(systemName: stage.systemImage)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(AppColors.emerald)
                        .frame(width: 52, height: 52)
                        .background(AppColors.emerald.opacity(0.14), in: Circle())
                        .symbolEffect(.pulse, value: stage)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("حديقتك الافتراضية")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppColors.emerald)
                            Spacer()
                            Text("\(summary.activeDaysCount) يوماً نشطاً")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(AppColors.secondaryText)
                        }
                        Text(stage.title)
                            .font(AppTypography.rowTitle)
                        Text(stage.subtitle)
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }

                ProgressBar(fraction: stageFraction, tint: AppColors.emerald, height: 6)
            }
        }
    }

    private var dailyMilestonesCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("معالم اليوم", systemImage: "sun.max.fill")
                .font(AppTypography.rowTitle)

            VStack(spacing: AppSpacing.xs) {
                ForEach(summary.dailyMilestones) { milestone in
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: milestone.isAchieved ? "checkmark.circle.fill" : milestone.systemImage)
                            .foregroundStyle(milestone.isAchieved ? AppColors.emerald : AppColors.secondaryText)
                            .frame(width: 24)
                        Text(milestone.title)
                            .font(.subheadline)
                            .foregroundStyle(milestone.isAchieved ? Color.primary : AppColors.secondaryText)
                        Spacer()
                        Text("+\(milestone.xpReward) XP")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(milestone.isAchieved ? AppColors.emerald : AppColors.secondaryText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                (milestone.isAchieved ? AppColors.emerald : AppColors.secondaryText).opacity(0.12),
                                in: Capsule()
                            )
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .appCard()
    }

    private var challengesSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("تحديات الاستمرارية", systemImage: "flag.checkered")
                .font(AppTypography.rowTitle)

            ForEach(summary.weeklyChallenges + summary.monthlyChallenges) { challenge in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(challenge.period.rawValue)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(challenge.period == .weekly ? AppColors.brightTeal : AppColors.goalPlum)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                (challenge.period == .weekly ? AppColors.brightTeal : AppColors.goalPlum).opacity(0.14),
                                in: Capsule()
                            )

                        Text(challenge.title)
                            .font(.subheadline.weight(.semibold))

                        Spacer()

                        Text("\(min(challenge.current, challenge.target))/\(challenge.target)")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(challenge.isCompleted ? AppColors.emerald : AppColors.secondaryText)
                    }

                    Text(challenge.subtitle)
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    ProgressBar(
                        fraction: challenge.fraction,
                        tint: challenge.isCompleted ? AppColors.emerald : AppColors.accent,
                        height: 6
                    )
                }
                .padding(.vertical, 4)
            }
        }
        .appCard()
    }

    private var badgesGridCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            let unlockedCount = summary.badges.filter(\.isUnlocked).count
            HStack {
                Label("شارات الإنجاز", systemImage: "rosette")
                    .font(AppTypography.rowTitle)
                Spacer()
                Text("\(unlockedCount) من \(summary.badges.count)")
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(AppColors.secondaryText)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                ForEach(summary.badges) { badge in
                    let tint = HabitColor(rawValue: badge.colorName)?.color ?? AppColors.accent
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: badge.systemImage)
                                .font(.title3)
                                .foregroundStyle(badge.isUnlocked ? tint : AppColors.secondaryText)
                                .frame(width: 36, height: 36)
                                .background(
                                    (badge.isUnlocked ? tint : AppColors.secondaryText).opacity(0.14),
                                    in: Circle()
                                )
                            Spacer()
                            Text("+\(badge.xpReward) XP")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(badge.isUnlocked ? tint : AppColors.secondaryText)
                        }

                        Text(badge.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(badge.isUnlocked ? Color.primary : AppColors.secondaryText)
                            .lineLimit(1)

                        Text(badge.subtitle)
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(2)

                        ProgressBar(
                            fraction: badge.progress,
                            tint: badge.isUnlocked ? tint : AppColors.secondaryText.opacity(0.5),
                            height: 4
                        )
                    }
                    .padding(10)
                    .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                    .opacity(badge.isUnlocked ? 1 : 0.72)
                }
            }
        }
        .appCard()
    }

    private var personalRecordsCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("الأرقام القياسية الشخصية", systemImage: "trophy.fill")
                .font(AppTypography.rowTitle)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AppSpacing.sm) {
                recordTile(title: "أطول سلسلة", value: ArabicCount.streakDays(summary.records.bestStreak), tint: AppColors.luminousAmber)
                recordTile(title: "أفضل يوم", value: "\(summary.records.bestDayCompletions) إنجاز", tint: AppColors.brightTeal)
                recordTile(title: "الأيام النشطة", value: "\(summary.records.totalActiveDays) يوم", tint: AppColors.emerald)
                recordTile(title: "أفضل أسبوع", value: "\(summary.records.bestWeekCompletions) إنجاز", tint: AppColors.electricIndigo)
            }
        }
        .appCard()
    }

    private func recordTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("سجل الإنجازات", systemImage: "clock.arrow.circlepath")
                .font(AppTypography.rowTitle)

            ForEach(summary.history.prefix(15)) { entry in
                HStack {
                    Image(systemName: "seal.fill")
                        .font(.caption)
                        .foregroundStyle(AppColors.luminousAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title)
                            .font(.subheadline.weight(.medium))
                        Text(entry.unlockedAt, format: .dateTime.day().month(.wide).year().locale(AppLocale.arabic))
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }
                    Spacer()
                    Text("+\(entry.xpAwarded) XP")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(AppColors.emerald)
                }
                .padding(.vertical, 3)
            }
        }
        .appCard()
    }
}
