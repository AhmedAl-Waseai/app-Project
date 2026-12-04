import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme
    @Environment(\.modelContext) private var context

    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var exportDocument = BackupDocument()
    @State private var exportFilename = "PersonalOS-backup"
    @State private var backupAlert: BackupAlert?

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
    @AppStorage(AppSettingsKeys.virtualGardenEnabled) private var virtualGardenEnabled = true
    @AppStorage(AppSettingsKeys.quietHoursEnabled) private var quietHoursEnabled = false
    @AppStorage(AppSettingsKeys.quietStartMinutes) private var quietStartMinutes = 22 * 60
    @AppStorage(AppSettingsKeys.quietEndMinutes) private var quietEndMinutes = 7 * 60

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
                        .tint(AppColors.accent)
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
                        customizationHubSection
                        languageSection
                        quietHoursSection
                    }
                    .formStyle(.grouped)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Form {
                        quietHoursSection
                        gamificationSection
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
            customizationHubSection
            languageSection
            quietHoursSection
            gamificationSection
            backupSection
            aboutSection
        }
        .formStyle(.grouped)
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
        } header: {
            Text("اللغة واتجاه الواجهة")
        } footer: {
            Text("يدعم التطبيق العربية (RTL) والإنجليزية (LTR) بشكل فوري.")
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

    private func refreshRemindersTask() {
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        Task { await HabitReminder.refreshAll(habits: habits) }
    }

    private var gamificationSection: some View {
        Section {
            Toggle("تفعيل النقاط والإنجازات", isOn: $gamificationEnabled)
            if gamificationEnabled {
                Toggle("الحديقة الافتراضية", isOn: $virtualGardenEnabled)
            }
        } header: {
            Text("التحفيز والمكافآت")
        } footer: {
            Text("نظام تحفيز اختياري يكافئ الاستمرارية ولا يعاقب أيام الراحة أو التوقف.")
        }
    }

    private var backupSection: some View {
        Section {
            Button("تصدير نسخة احتياطية", systemImage: "square.and.arrow.up") {
                prepareExport()
            }

            Button("استيراد نسخة احتياطية", systemImage: "square.and.arrow.down") {
                showsImporter = true
            }
        } header: {
            Text("النسخ الاحتياطي")
        } footer: {
            Text("ملف واحد فيه عاداتك ومهامك وأهدافك ومجموعاتك. الاستيراد يضيف ما ينقص ولا يحذف أي شيء موجود. احفظ الملف في iCloud Drive أو أرسله لنفسك.")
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
