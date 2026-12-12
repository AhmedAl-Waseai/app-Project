import SwiftUI
import SwiftData
import Combine

/// شاشة الطوارئ والتعافي للعادات الضارة (تدمج قوانين العادات الذرية + مفاهيم كتاب "ممتلئ بالفراغ").
struct BadHabitSOSView: View {
    let habit: Habit

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var profile: BadHabitRecoveryProfile
    @State private var events: [BadHabitRecoveryEvent] = []
    @State private var remainingSeconds: Int = 300
    @State private var isTimerRunning = false
    @State private var selectedTrigger: EmotionalTrigger = .boredom
    @State private var reflectionNote = ""
    @State private var showsSlipSheet = false
    @State private var showsEditProfile = false

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(habit: Habit) {
        self.habit = habit
        let loaded = BadHabitRecoveryPersistence.profile(for: habit.id)
        _profile = State(initialValue: loaded)
        _remainingSeconds = State(initialValue: max(loaded.sosDurationSeconds, 60))
    }

    private var stats: (cleanDays: Int, totalDays: Int, rate: Double, urgesResisted: Int, topTrigger: EmotionalTrigger?) {
        BadHabitRecoveryPersistence.recoveryStats(for: habit)
    }

    private var timerText: String {
        let m = remainingSeconds / 60
        let s = remainingSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    recoveryOverviewCard
                    urgeSurfingCard
                    atomicCostAndIdentityCard
                    alternativesCard
                    emotionalDiagnosisCard
                }
                .appScreenContent(maxWidth: 740)
            }
            .appScreenBackground()
            .appIslandInformationalHeader("درع التعافي — \(habit.name)", onClose: { dismiss() }) {
                Button {
                    showsEditProfile = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 44, height: 44)
                        .appControlSurface(shape: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("تخصيص")
            }
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("تخصيص", systemImage: "slider.horizontal.3") {
                        showsEditProfile = true
                    }
                }
            }
            #endif
            .onAppear {
                events = BadHabitRecoveryPersistence.events(for: habit.id)
            }
            .onReceive(timer) { _ in
                guard isTimerRunning else { return }
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                } else {
                    isTimerRunning = false
                }
            }
            .sheet(isPresented: $showsSlipSheet) {
                slipDiagnosisSheet
            }
            .sheet(isPresented: $showsEditProfile) {
                editProfileSheet
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 680)
        #endif
    }

    private var recoveryOverviewCard: some View {
        let pct = Int((stats.rate * 100).rounded())
        return AtmosphericGlowCard(glowColor: AppColors.emerald, glowAlignment: .topLeading) {
            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: max(stats.rate, 0.05),
                    tint: AppColors.emerald,
                    lineWidth: 9,
                    centerValue: "\(pct)٪",
                    centerSubtitle: "نسبة الصمود"
                )
                .frame(width: 88, height: 88)

                VStack(alignment: .leading, spacing: 6) {
                    Text("رحلة التعافي خلال ٣٠ يوماً")
                        .font(AppTypography.rowTitle)

                    Text("أيام نظيفة: \(stats.cleanDays) من \(stats.totalDays) · رغبات قاومتها: \(stats.urgesResisted)")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)

                    if let top = stats.topTrigger {
                        Label("أكثر محفّز شعوري: \(top.title)", systemImage: top.systemImage)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AppColors.luminousAmber)
                    }
                }
            }
        }
    }

    private var urgeSurfingCard: some View {
        let total = max(profile.sosDurationSeconds, 60)
        let progress = 1.0 - (Double(remainingSeconds) / Double(total))

        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            Label("مؤقت تهدئة الرغبة (حاجز الـ 5 دقائق)", systemImage: "wind")
                .font(AppTypography.rowTitle)

            Text("الرغبة القهرية تشبه الموجة: تشتد لدقائق ثم تنحسر. تنفّس بعمق ولا تتخذ قراراً قبل انتهاء المؤقت.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            HStack(spacing: AppSpacing.md) {
                CountdownRing(
                    progress: progress,
                    tint: AppColors.brightTeal,
                    lineWidth: 8,
                    centerValue: timerText,
                    centerSubtitle: isTimerRunning ? "تنفّس بهدوء" : "جاهز"
                )
                .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Button {
                        withAnimation(.snappy) { isTimerRunning.toggle() }
                    } label: {
                        Label(isTimerRunning ? "إيقاف مؤقت" : "بدء التهدئة الآن", systemImage: isTimerRunning ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        logUrgeResisted()
                    } label: {
                        Label("تجاوزت الرغبة بنجاح!", systemImage: "checkmark.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.emerald)
                }
            }
        }
        .appCard()
    }

    private var atomicCostAndIdentityCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("هويتك الجديدة والتكلفة الحقيقية", systemImage: "person.fill.checkmark")
                .font(AppTypography.rowTitle)

            Text(profile.newIdentity)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(AppColors.accent)
                .padding(.vertical, 4)

            ForEach(profile.costReasons, id: \.self) { reason in
                Label(reason, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AppColors.luminousAmber)
            }
        }
        .appCard()
    }

    private var alternativesCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Label("ما الذي يملأ الفراغ الآن؟", systemImage: "sparkles")
                .font(AppTypography.rowTitle)

            Text("بدلاً من المسكّن المؤقت، اختر بديلاً صحياً سريعاً:")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            ForEach(profile.healthyAlternatives, id: \.self) { alt in
                HStack(spacing: 8) {
                    Image(systemName: "arrow.uturn.left.circle.fill")
                        .foregroundStyle(AppColors.brightTeal)
                    Text(alt)
                        .font(.subheadline)
                    Spacer()
                }
                .padding(.vertical, 4)
            }
        }
        .appCard()
    }

    private var emotionalDiagnosisCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("تشخيص دون جلد ذات", systemImage: "heart.text.square")
                    .font(AppTypography.rowTitle)
                Spacer()
                Button("تسجيل زلّة للتشخيص") {
                    showsSlipSheet = true
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.emberCoral)
            }

            Text("الزلّة لا تمحو أيام صمودك السابقة؛ سجل الشعور الذي سبقها لتفهم جذر المشكلة وتعالجه.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)

            if !events.isEmpty {
                Divider()
                ForEach(events.prefix(5)) { event in
                    HStack {
                        Image(systemName: event.kind == .urgeResisted ? "shield.checkmark.fill" : "waveform.path.ecg")
                            .foregroundStyle(event.kind == .urgeResisted ? AppColors.emerald : AppColors.luminousAmber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.kind == .urgeResisted ? "مقاومة رغبة بنجاح" : (event.trigger?.title ?? "زلّة عابرة"))
                                .font(.caption.weight(.semibold))
                            if !event.note.isEmpty {
                                Text(event.note)
                                    .font(.caption2)
                                    .foregroundStyle(AppColors.secondaryText)
                            }
                        }
                        Spacer()
                        Text(event.dayKey)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AppColors.secondaryText)
                    }
                }
            }
        }
        .appCard()
    }

    private var slipDiagnosisSheet: some View {
        NavigationStack {
            Form {
                Section("ما الشعور الذي سبق الرغبة؟ (ممتلئ بالفراغ)") {
                    Picker("الشعور", selection: $selectedTrigger) {
                        ForEach(EmotionalTrigger.allCases) { trig in
                            Label(trig.title, systemImage: trig.systemImage).tag(trig)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("الاحتياج الحقيقي") {
                    Text(selectedTrigger.suggestedHealthyNeed)
                        .font(.subheadline)
                        .foregroundStyle(AppColors.brightTeal)
                }

                Section("ملاحظة سريعة للدرس المستفاد") {
                    TextField("ما الذي سأفعله بشكل مختلف المرة القادمة؟", text: $reflectionNote, axis: .vertical)
                }
            }
            .navigationTitle("تشخيص اللحظة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { showsSlipSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ التشخيص") {
                        let today = DayKey.today(calendar: .gregorian())
                        _ = ActivityProgressEngine.recordRecoveryEvent(
                            habit: habit,
                            kind: .slipLogged,
                            trigger: selectedTrigger,
                            note: reflectionNote.trimmingCharacters(in: .whitespacesAndNewlines),
                            on: today,
                            in: context
                        )
                        try? context.save()
                        events = BadHabitRecoveryPersistence.events(for: habit.id)
                        reflectionNote = ""
                        showsSlipSheet = false
                    }
                }
            }
        }
    }

    private var editProfileSheet: some View {
        NavigationStack {
            Form {
                Section("الهوية الجديدة (العادات الذرية)") {
                    TextField("أنا شخص...", text: $profile.newIdentity)
                }
                Section("أول بديل صحي عند لحظة الضعف") {
                    TextField("البديل الأول", text: Binding(
                        get: { profile.healthyAlternatives.first ?? "" },
                        set: { val in
                            if profile.healthyAlternatives.isEmpty {
                                profile.healthyAlternatives = [val]
                            } else {
                                profile.healthyAlternatives[0] = val
                            }
                        }
                    ))
                }
                Section("مدة مؤقت التهدئة") {
                    Stepper("\(profile.sosDurationSeconds / 60) دقائق", value: $profile.sosDurationSeconds, in: 60...900, step: 60)
                }
            }
            .navigationTitle("تخصيص درع التعافي")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        BadHabitRecoveryPersistence.saveProfile(profile, for: habit.id)
                        remainingSeconds = profile.sosDurationSeconds
                        showsEditProfile = false
                    }
                }
            }
        }
    }

    private func logUrgeResisted() {
        let today = DayKey.today(calendar: .gregorian())
        _ = ActivityProgressEngine.recordRecoveryEvent(
            habit: habit,
            kind: .urgeResisted,
            on: today,
            in: context
        )
        try? context.save()
        events = BadHabitRecoveryPersistence.events(for: habit.id)
        isTimerRunning = false
        remainingSeconds = profile.sosDurationSeconds
    }
}
