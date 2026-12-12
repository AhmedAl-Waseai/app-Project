import SwiftUI
import SwiftData

/// نافذة سريعة لتسجيل أو تصحيح الصفحة التي وصل إليها المستخدم في الكتاب، وتعديل إنجاز اليوم عند التقليب بالخطأ.
struct BookProgressUpdateSheet: View {
    let habit: Habit

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var currentPage: Int
    @State private var newPage: Int
    @State private var totalPages: Int?
    @State private var minutesSpent: Int = 20
    @State private var todayLoggedPages: Int = 0
    @State private var didLoadToday = false

    init(habit: Habit) {
        self.habit = habit
        let book = HabitSmartPersistence.profile(for: habit.id).bookConfig
        _currentPage = State(initialValue: max(book.currentPage, 1))
        _newPage = State(initialValue: max(book.currentPage, 1))
        _totalPages = State(initialValue: book.totalPages)
        _minutesSpent = State(initialValue: book.useFocusTimer ? book.focusMinutes : 0)
    }

    private var pagesReadDelta: Int {
        max(newPage - currentPage, 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("تقدم القراءة") {
                    LabeledContent("الصفحة المسجّلة سابقاً", value: "\(currentPage)")

                    Stepper(value: $newPage, in: 1...(totalPages ?? 10000)) {
                        HStack {
                            Text("الصفحة الحالية الفعلية")
                            Spacer()
                            Text("\(newPage)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(habit.color)
                        }
                    }

                    if newPage < currentPage {
                        Text("سيتم تصحيح موضع الكتاب للخلف إلى صفحة \(newPage) دون احتساب صفحات إضافية.")
                            .font(.caption)
                            .foregroundStyle(AppColors.luminousAmber)
                    } else {
                        LabeledContent("الصفحات المضافة الآن", value: "\(pagesReadDelta) صفحة")
                    }
                }

                Section {
                    Stepper(value: $todayLoggedPages, in: 0...(totalPages ?? 10000)) {
                        HStack {
                            Text("إنجاز اليوم المسجّل")
                            Spacer()
                            Text("\(todayLoggedPages) صفحة")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(AppColors.emerald)
                        }
                    }

                    if todayLoggedPages > 0 {
                        Button("تصفير إنجاز اليوم", role: .destructive) {
                            todayLoggedPages = 0
                        }
                        .font(.caption)
                    }
                } header: {
                    Text("تعديل إنجاز اليوم")
                } footer: {
                    Text("إذا قلبت صفحات بالخطأ يمكنك تعديل إجمالي صفحات اليوم أو تصفيرها من هنا.")
                }

                Section("الوقت المنقضي (اختياري)") {
                    Stepper("\(minutesSpent) دقيقة", value: $minutesSpent, in: 0...300, step: 5)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .appIslandSheetHeader("تحديث قراءة الكتاب", canSave: true, onCancel: { dismiss() }, onSave: save)
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ الإنجاز", action: save)
                }
            }
            #endif
            .onAppear {
                guard !didLoadToday else { return }
                didLoadToday = true
                let today = DayKey.today(calendar: .gregorian())
                todayLoggedPages = HabitProgressService.count(for: habit.id, on: today, in: context)
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 420)
        #endif
    }

    private func save() {
        let today = DayKey.today(calendar: .gregorian())
        let previousTodayCount = HabitProgressService.count(for: habit.id, on: today, in: context)
        let didEditTodayDirectly = todayLoggedPages != previousTodayCount
        let finalTodayCount = didEditTodayDirectly ? todayLoggedPages : (previousTodayCount + pagesReadDelta)

        HabitSmartPersistence.updateProfile(for: habit.id) { profile in
            profile.bookConfig.currentPage = newPage
            profile.bookConfig.lastPDFPageIndex = max(newPage - 1, 0)
        }

        if didEditTodayDirectly {
            HabitSmartPersistence.setTodayPages(finalTodayCount, toPage: newPage, for: habit.id, on: today)
            HabitProgressService.setCount(finalTodayCount, for: habit, on: today, in: context)
            if minutesSpent > 0 {
                _ = ActivityProgressEngine.recordReadingSession(
                    bookID: nil,
                    habit: habit,
                    pagesRead: 0,
                    fromPage: currentPage,
                    toPage: newPage,
                    durationSeconds: minutesSpent * 60,
                    isDigital: false,
                    on: today,
                    in: context
                )
            }
        } else {
            _ = ActivityProgressEngine.recordReadingSession(
                bookID: nil,
                habit: habit,
                pagesRead: pagesReadDelta,
                fromPage: currentPage,
                toPage: newPage,
                durationSeconds: minutesSpent * 60,
                isDigital: false,
                on: today,
                in: context
            )
        }

        try? context.save()
        WidgetSync.refresh(in: context)
        Task { await HabitReminder.refresh(habit: habit) }
        dismiss()
    }
}
