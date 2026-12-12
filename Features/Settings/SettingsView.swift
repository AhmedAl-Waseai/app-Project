import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Environment(\.modelContext) private var context

    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var showsUnencryptedExportWarning = false
    @State private var exportDocument = BackupDocument()
    @State private var exportFilename = "PersonalOS-backup"
    @State private var backupAlert: BackupAlert?
    @State private var financeReminderAlertMessage: String?
    @State private var recoveryPrivacy = BadHabitRecoveryPersistence.privacySettings()

    private struct BackupAlert: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    /// يظهر زر الإغلاق الثابت عندما تُعرض الإعدادات كنافذة منبثقة.
    /// (في نافذة الإعدادات المستقلة على الماك لا حاجة له.)
    var showsCloseButton: Bool = false

    @AppStorage(AppSettingsKeys.onboarding) private var hasCompletedOnboarding = true
    @AppStorage(AppSettingsKeys.language) private var languageRaw = AppLanguage.arabic.rawValue
    @AppStorage(AppSettingsKeys.gamificationEnabled) private var gamificationEnabled = true
    @AppStorage(AppSettingsKeys.financePrivacyLockEnabled) private var financePrivacyLockEnabled = false
    @AppStorage(AppSettingsKeys.financeHideAmounts) private var financeHideAmounts = false
    @AppStorage(AppSettingsKeys.financeObligationRemindersEnabled) private var financeObligationRemindersEnabled = false
    @AppStorage(AppSettingsKeys.financeObligationReminderDaysBefore) private var financeObligationReminderDaysBefore = 1
    @AppStorage(AppSettingsKeys.financeObligationReminderMinutes) private var financeObligationReminderMinutes = 9 * 60
    @AppStorage(AppSettingsKeys.financeObligationReminderIncludeAmount) private var financeObligationReminderIncludeAmount = false
    @AppStorage(AppSettingsKeys.widgetHideTitles) private var widgetHideTitles = false
    @AppStorage(AppSettingsKeys.virtualGardenEnabled) private var virtualGardenEnabled = true
    @AppStorage(AppSettingsKeys.quietHoursEnabled) private var quietHoursEnabled = false
    @AppStorage(AppSettingsKeys.quietStartMinutes) private var quietStartMinutes = 22 * 60
    @AppStorage(AppSettingsKeys.quietEndMinutes) private var quietEndMinutes = 7 * 60
    @AppStorage(AppSettingsKeys.notificationSoundID) private var generalSoundRaw = AppNotificationSound.systemDefault.rawValue
    @AppStorage(AppSettingsKeys.adhkarNotificationSoundID) private var adhkarSoundRaw = AppNotificationSound.warmGlow.rawValue
    @AppStorage(AppSettingsKeys.weekStartWeekdayOverride) private var weekStartWeekdayOverride = 0

    var body: some View {
        NavigationStack {
            settingsContent
            .navigationTitle("الإعدادات")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                #if os(macOS)
                ToolbarItem(placement: .primaryAction) {
                    Button("إغلاق", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
                #elseif os(iOS)
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم", systemImage: "checkmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .tint(theme.colorIdentity.accent)
                }
                #endif
            }
            .fileExporter(
                isPresented: $showsExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: exportFilename
            ) { result in
                if case .failure(let error) = result {
                    backupAlert = BackupAlert(title: "تعذّر حفظ النسخة", message: error.localizedDescription)
                }
            }
            .fileImporter(
                isPresented: $showsImporter,
                allowedContentTypes: [.json]
            ) { result in
                handleImport(result)
            }
            .alert(
                backupAlert?.title ?? "",
                isPresented: Binding(
                    get: { backupAlert != nil },
                    set: { if !$0 { backupAlert = nil } }
                )
            ) {
                Button("حسناً", role: .cancel) {}
            } message: {
                Text(backupAlert?.message ?? "")
            }
            .alert(
                "الإشعارات غير مفعّلة",
                isPresented: Binding(
                    get: { financeReminderAlertMessage != nil },
                    set: { if !$0 { financeReminderAlertMessage = nil } }
                )
            ) {
                Button("حسناً", role: .cancel) {}
            } message: {
                Text(financeReminderAlertMessage ?? "")
            }
            .alert("تنبيه: ملف النسخة غير مشفّر", isPresented: $showsUnencryptedExportWarning) {
                Button("متابعة التصدير") {
                    prepareExport()
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("سيتم تصدير النسخة الاحتياطية بصيغة JSON غير مشفّرة. احفظ الملف في مكان آمن ولا تشاركه مع أطراف غير موثوقة.")
            }
            #if os(macOS)
            .frame(minWidth: 580, minHeight: 580)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if showsCloseButton {
                    HStack {
                        Spacer()
                        Button("تم") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                    .padding(AppSpacing.md)
                    .background(.bar)
                }
            }
            #endif
        }
    }


    /// macOS settings use a two-column workspace when the window can support it;
    /// compact windows and iPhone retain one native, continuous form.
    @ViewBuilder
    private var settingsContent: some View {
        #if os(macOS)
        GeometryReader { geometry in
            if geometry.size.width >= 900 {
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    Form {
                        visualThemeSection
                        customizationHubSection
                        languageSection
                        weekStartSection
                        notificationSoundsSection
                    }
                    .formStyle(.grouped)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Form {
                        quietHoursSection
                        financeObligationReminderSection
                        gamificationSection
                        recoveryPrivacySection
                        backupSection
                        aboutSection
                    }
                    .formStyle(.grouped)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, AppSpacing.sm)
            } else {
                allSettingsForm
            }
        }
        #else
        allSettingsForm
        #endif
    }

    private var allSettingsForm: some View {
        Form {
            visualThemeSection
            customizationHubSection
            languageSection
            weekStartSection
            notificationSoundsSection
            quietHoursSection
            financeObligationReminderSection
            gamificationSection
            recoveryPrivacySection
            backupSection
            aboutSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .appScreenBackground()
        .tint(theme.colorIdentity.accent)
    }

    private var visualThemeSection: some View {
        let appearanceBinding = Binding<AppAppearance>(
            get: { theme.appearance },
            set: { theme.appearanceName = $0.rawValue }
        )
        return Section {
            VisualThemePickerRow()

            Picker("الوضع", selection: appearanceBinding) {
                ForEach(AppAppearance.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("المظهر")
        } footer: {
            Text("اختر بين كلاسيك وصقيع (Frost) وأورورا (Aurora). يعمل كل ثيم في الوضع الفاتح والداكن فوراً.")
        }
    }

    private var customizationHubSection: some View {
        Section {
            NavigationLink {
                AppearanceCustomizationView()
            } label: {
                HStack(spacing: AppSpacing.md) {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(AppColors.accent.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("التحكم في المظهر والتخصيص")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)

                        Text("الألوان، الداكن والفاتح، ترتيب الشريط والبطاقات، وأيقونة التطبيق")
                            .font(.caption)
                            .foregroundStyle(AppColors.secondaryText)
                            .lineLimit(2)
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("المظهر والتخطيط")
        }
    }

    private var languageSection: some View {
        let selectedLanguage = Binding<AppLanguage>(
            get: { AppLanguage(rawValue: languageRaw) ?? .arabic },
            set: { languageRaw = $0.rawValue }
        )
        return Section {
            Picker("اللغة / Language", selection: selectedLanguage) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.title).tag(lang)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: languageRaw) { _, _ in
                WidgetSync.refresh(in: context)
            }
        } header: {
            Text("اللغة واتجاه الواجهة")
        } footer: {
            Text("يدعم التطبيق العربية (RTL) والإنجليزية (LTR) بشكل فوري.")
        }
    }

    private var weekStartSection: some View {
        Section {
            Picker("بداية الأسبوع", selection: $weekStartWeekdayOverride) {
                Text("تلقائي حسب النظام").tag(0)
                Text("السبت").tag(7)
                Text("الأحد").tag(1)
                Text("الإثنين").tag(2)
            }
        } header: {
            Text("التقويم وبداية الأسبوع")
        } footer: {
            Text("يُستخدم هذا الإعداد في التقويم الموحد والتخطيط الأسبوعي.")
        }
    }

    private var quietHoursSection: some View {
        let startBinding = Binding<Date>(
            get: { HabitReminder.date(fromMinutes: quietStartMinutes) },
            set: { quietStartMinutes = HabitReminder.minutes(from: $0) }
        )
        let endBinding = Binding<Date>(
            get: { HabitReminder.date(fromMinutes: quietEndMinutes) },
            set: { quietEndMinutes = HabitReminder.minutes(from: $0) }
        )
        return Section {
            Toggle("تفعيل ساعات الهدوء", isOn: $quietHoursEnabled)
            if quietHoursEnabled {
                DatePicker("من", selection: startBinding, displayedComponents: .hourAndMinute)
                DatePicker("إلى", selection: endBinding, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("ساعات الهدوء للتذكيرات")
        } footer: {
            Text("لا تُجدول تذكيرات العادات خلال فترة الهدوء المحددة.")
        }
        .onChange(of: quietHoursEnabled) { _, _ in refreshRemindersTask() }
        .onChange(of: quietStartMinutes) { _, _ in refreshRemindersTask() }
        .onChange(of: quietEndMinutes) { _, _ in refreshRemindersTask() }
    }

    private var notificationSoundsSection: some View {
        let generalBinding = Binding<AppNotificationSound>(
            get: { AppNotificationSound(rawValue: generalSoundRaw) ?? .systemDefault },
            set: {
                generalSoundRaw = $0.rawValue
                NotificationSoundService.shared.playPreview($0)
                refreshRemindersTask()
            }
        )
        let adhkarBinding = Binding<AppNotificationSound>(
            get: { AppNotificationSound(rawValue: adhkarSoundRaw) ?? .warmGlow },
            set: {
                adhkarSoundRaw = $0.rawValue
                NotificationSoundService.shared.playPreview($0)
                Task { await AdhkarReminderService.syncFromDefaults() }
            }
        )
        return Section {
            HStack(spacing: AppSpacing.sm) {
                Picker("نغمة العادات والتنبيهات", selection: generalBinding) {
                    ForEach(AppNotificationSound.allCases) { sound in
                        Label(sound.title, systemImage: sound.systemImage).tag(sound)
                    }
                }
                Button {
                    NotificationSoundService.shared.playPreview(generalBinding.wrappedValue)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(theme.colorIdentity.accent)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("معاينة نغمة العادات")
            }

            HStack(spacing: AppSpacing.sm) {
                Picker("نغمة الأذكار", selection: adhkarBinding) {
                    ForEach(AppNotificationSound.allCases) { sound in
                        Label(sound.title, systemImage: sound.systemImage).tag(sound)
                    }
                }
                Button {
                    NotificationSoundService.shared.playPreview(adhkarBinding.wrappedValue)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(AppColors.emerald)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("معاينة نغمة الأذكار")
            }
        } header: {
            Text("أصوات الإشعارات")
        } footer: {
            Text("اختر نغمة مخصصة لتذكيرات العادات ونغمة مستقلة لأذكار الصباح والمساء مع معاينة فورية.")
        }
    }

    private func refreshRemindersTask() {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        Task {
            await HabitReminder.refreshAll(habits: habits)
            await AdhkarReminderService.syncFromDefaults()
        }
    }

    private var financeObligationReminderSection: some View {
        Section {
            Toggle("تذكير الالتزامات المالية", isOn: $financeObligationRemindersEnabled)
                .onChange(of: financeObligationRemindersEnabled) { _, enabled in
                    handleFinanceReminderToggle(enabled)
                }

            if financeObligationRemindersEnabled {
                Stepper(value: $financeObligationReminderDaysBefore, in: 0...14) {
                    Text("قبل الاستحقاق بـ \(financeObligationReminderDaysBefore) يوم")
                }

                DatePicker(
                    "وقت التذكير",
                    selection: financeReminderTimeBinding,
                    displayedComponents: .hourAndMinute
                )

                Toggle("إظهار المبلغ في التذكير", isOn: $financeObligationReminderIncludeAmount)
            }
        } header: {
            Text("تذكيرات الالتزامات")
        } footer: {
            Text("يُذكرك بأقرب الالتزامات غير المدفوعة قبل الاستحقاق ويومه. تبقى الصياغة محايدة عند تفعيل قفل المالية، ولا يُطلب إذن الإشعارات إلا عند تفعيل هذا الخيار.")
        }
    }

    private var financeReminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                let minutes = min(1439, max(0, financeObligationReminderMinutes))
                return Calendar.gregorian().date(
                    bySettingHour: minutes / 60,
                    minute: minutes % 60,
                    second: 0,
                    of: .now
                ) ?? .now
            },
            set: { date in
                let components = Calendar.gregorian().dateComponents([.hour, .minute], from: date)
                financeObligationReminderMinutes = (components.hour ?? 9) * 60 + (components.minute ?? 0)
            }
        )
    }

    private func handleFinanceReminderToggle(_ enabled: Bool) {
        guard enabled else {
            Task { await FinanceObligationReminder.refresh(in: context) }
            return
        }
        Task {
            let granted = await FinanceObligationReminder.requestAuthorization()
            if granted {
                await FinanceObligationReminder.refresh(in: context)
            } else {
                financeObligationRemindersEnabled = false
                financeReminderAlertMessage = "لم يُسمح بالإشعارات. يمكنك تفعيلها لاحقاً من إعدادات الجهاز › الإشعارات › Personal OS."
            }
        }
    }

    private var gamificationSection: some View {
        Section {
            Toggle("قفل قسم المالية بالبصمة / رمز الدخول", isOn: $financePrivacyLockEnabled)
            Toggle("إخفاء الأرقام المالية افتراضياً", isOn: $financeHideAmounts)
            Toggle("إخفاء العناوين في الودجت", isOn: $widgetHideTitles)
                .onChange(of: widgetHideTitles) { _, _ in
                    WidgetSync.refresh(in: context)
                }
            Toggle("تفعيل النقاط والإنجازات", isOn: $gamificationEnabled)
            if gamificationEnabled {
                Toggle("الحديقة الافتراضية", isOn: $virtualGardenEnabled)
            }
        } header: {
            Text("الخصوصية والتحفيز")
        } footer: {
            Text("نظام تحفيز اختياري يكافئ الاستمرارية ولا يعاقب أيام الراحة أو التوقف.")
        }
    }

    private var recoveryPrivacySection: some View {
        Section {
            Toggle("إخفاء تفاصيل التعافي في شاشة القفل", isOn: recoveryPrivacyBinding(\.hideDetailsOnLockScreen))
            Toggle("استبعاد التعافي من السجل العام", isOn: recoveryPrivacyBinding(\.excludeFromPublicActivityFeed))
            Toggle("تضمين بيانات التعافي في النسخ الاحتياطي", isOn: recoveryPrivacyBinding(\.includeInBackup))
            Toggle("تعطيل حفظ الملاحظات والموقع التفصيلي", isOn: recoveryPrivacyBinding(\.disableDetailedNotes))
        } header: {
            Text("خصوصية التعافي")
        } footer: {
            Text("تتحكم هذه الخيارات في حماية بيانات التعافي الحساسة داخل الإشعارات والنشاط العام والنسخ الاحتياطي.")
        }
    }

    private func recoveryPrivacyBinding(_ keyPath: WritableKeyPath<RecoveryPrivacySettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { recoveryPrivacy[keyPath: keyPath] },
            set: { newValue in
                recoveryPrivacy[keyPath: keyPath] = newValue
                BadHabitRecoveryPersistence.savePrivacySettings(recoveryPrivacy)
            }
        )
    }

    private var backupSection: some View {
        Section {
            Button("تصدير نسخة احتياطية", systemImage: "square.and.arrow.up") {
                showsUnencryptedExportWarning = true
            }

            Button("استيراد نسخة احتياطية", systemImage: "square.and.arrow.down") {
                showsImporter = true
            }
        } header: {
            Text("النسخ الاحتياطي")
        } footer: {
            Text("ملف JSON غير مشفّر يحتوي عاداتك ومهامك وأهدافك ومجموعاتك وبياناتك المالية وسجلات النوم وإعداداتك. الاستيراد يضيف ما ينقص ولا يحذف أي شيء موجود.")
        }
    }

    private func prepareExport() {
        do {
            let data = try BackupService.export(from: context)
            exportDocument = BackupDocument(data: data)
            exportFilename = "PersonalOS-\(DayKey.today(calendar: .gregorian()).rawValue)"
            showsExporter = true
        } catch {
            backupAlert = BackupAlert(title: "تعذّر إنشاء النسخة", message: error.localizedDescription)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            backupAlert = BackupAlert(title: "تعذّر فتح الملف", message: error.localizedDescription)
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            do {
                let data = try Data(contentsOf: url)
                let summary = try BackupService.restore(data, into: context)
                WidgetSync.refresh(in: context)
                let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
                Task { await HabitReminder.refreshAll(habits: habits) }
                Task { await FinanceObligationReminder.refresh(in: context) }

                if summary.isEmpty {
                    backupAlert = BackupAlert(
                        title: "تم الاستيراد",
                        message: "كل ما في الملف موجود عندك أصلاً، فلم يُضف شيء."
                    )
                } else {
                    backupAlert = BackupAlert(
                        title: "تم الاستيراد",
                        message: "عادات جديدة: \(summary.habitsAdded) · أيام إنجاز مضافة: \(summary.logsAdded) · مهام: \(summary.tasksAdded) · أهداف: \(summary.goalsAdded)"
                    )
                }
            } catch {
                backupAlert = BackupAlert(title: "تعذّر الاستيراد", message: error.localizedDescription)
            }
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("الإصدار", value: version)

            Button("إعادة الجولة التعريفية") {
                hasCompletedOnboarding = false
            }

            Button("إعادة ضبط المظهر") {
                withAnimation(.snappy) {
                    theme.reset()
                }
            }
        } header: {
            Text("حول التطبيق")
        } footer: {
            Text("Personal OS — مساحتك الهادئة للعادات والمهام. تظهر الجولة التعريفية مجدداً عند فتح التطبيق في المرة القادمة.")
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}

#Preview {
    SettingsView()
        .environment(AppTheme.preview())
        .modelContainer(AppModelContainer.make(inMemory: true))
}
