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

struct HabitReportView: View {
    let habits: [Habit]
    let groups: [ItemGroup]

    @Environment(\.dismiss) private var dismiss

    @State private var exportDocument: ReportExportDocument?
    @State private var exportType: UTType = .pdf
    @State private var showsExporter = false
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            HabitReportContent(habits: habits, groups: groups)
                .navigationTitle("تقرير الإنجاز")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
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
}

struct HabitReportContent: View {
    let habits: [Habit]
    let groups: [ItemGroup]

    @State private var tab: ReportTab = .analytics

    private enum ReportTab: String, CaseIterable, Identifiable {
        case analytics = "التحليلات"
        case calendar = "التقويم والنظرة السنوية"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.md) {
                Picker("العرض", selection: $tab) {
                    ForEach(ReportTab.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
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

        return AtmosphericGlowCard(glowColor: AppColors.luminousAmber, glowAlignment: .topLeading) {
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
                    CountdownRing(
                        progress: weekly.fraction,
                        tint: weekly.fraction >= 1 ? AppColors.emerald : AppColors.luminousAmber,
                        lineWidth: 10,
                        centerValue: "\(percent)٪",
                        centerSubtitle: "\(weekly.done)/\(weekly.total)"
                    )
                    .frame(width: 108, height: 108)

                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        statLine(title: "اليوم", value: "\(report.today.done) من \(report.today.total)", icon: "sun.max.fill", tint: AppColors.luminousAmber)
                        statLine(title: "سلسلة حالية", value: report.bestStreak == 0 ? "—" : ArabicCount.streakDays(report.bestStreak), icon: "flame.fill", tint: AppColors.emberCoral)
                        statLine(title: "أقوى يوم", value: report.bestWeekday.map { Weekday.fullName($0.weekday) } ?? "—", icon: "star.fill", tint: AppColors.brightTeal)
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
                ReportLineChart(points: points, tint: AppColors.electricIndigo)
                    .frame(height: 145)
            }
        }
    }

    private var weekdayCard: some View {
        let points = report.weekdayAverages.map {
            ReportLineChart.Point(label: Weekday.shortName($0.weekday), value: $0.average)
        }

        return AtmosphericGlowCard(glowColor: AppColors.brightTeal, glowAlignment: .topTrailing) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Label("أداؤك حسب أيام الأسبوع", systemImage: "calendar")
                    .font(AppTypography.rowTitle)
                ReportLineChart(points: points, tint: AppColors.brightTeal)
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
    var tint: Color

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
                                colors: [tint.opacity(0.26), tint.opacity(0.01)],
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
                        .stroke(tint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .shadow(color: tint.opacity(0.35), radius: 6)

                        ForEach(Array(coords.enumerated()), id: \.offset) { _, coord in
                            Circle()
                                .fill(AppColors.cardBackground)
                                .frame(width: 8, height: 8)
                                .overlay {
                                    Circle()
                                        .stroke(tint, lineWidth: 2)
                                }
                                .position(coord)
                        }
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
