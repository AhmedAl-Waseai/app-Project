import SwiftUI
import SwiftData

/// بطاقة «تركيز اليوم» — مبنية على أفكار «العادات الذرية»:
/// - يوم مزدحم: تظهر النسخة الصغيرة لكل عادة (قاعدة الدقيقتين) حتى لا تنقطع السلسلة.
/// - لا تفوّتها مرتين: العادات التي فاتتك آخر مرة وما أنجزتها اليوم.
/// - تصويت الهوية: كل إنجاز هو صوت للشخص الذي تريد أن تصير إليه.
struct TodayFocusCard: View {
    @Environment(\.modelContext) private var context
    @Query private var habits: [Habit]
    @AppStorage(AppSettingsKeys.busyDayKey) private var busyDayKey: String = ""

    private var todayKey: String {
        DayKey.today(calendar: .gregorian()).rawValue
    }

    private var isBusy: Bool { busyDayKey == todayKey }

    private var scheduledToday: [Habit] {
        habits.filter { $0.existed() && $0.isScheduled() }
    }

    private var pending: [Habit] {
        scheduledToday.filter { !$0.isCompleted() }
    }

    private var atRisk: [Habit] {
        pending.filter { $0.isAtRisk() }
    }

    private var identityVote: String? {
        scheduledToday.first { $0.isCompleted() && !$0.identity.isEmpty }?.identity
    }

    private var busyBinding: Binding<Bool> {
        Binding(
            get: { isBusy },
            set: { busyDayKey = $0 ? todayKey : "" }
        )
    }

    var body: some View {
        if scheduledToday.isEmpty {
            EmptyView()
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                Label("تركيز اليوم", systemImage: "scope")
                    .font(AppTypography.rowTitle)

                Spacer(minLength: AppSpacing.sm)

                Toggle(isOn: busyBinding) {
                    Text("يوم مزدحم")
                        .font(.subheadline)
                }
                .toggleStyle(.switch)
                .fixedSize()
            }

            if isBusy {
                busyContent
            } else {
                normalContent
            }

            if let vote = identityVote {
                Label("صوّتّ اليوم لهويتك: «\(vote)»", systemImage: "hand.thumbsup.fill")
                    .font(.footnote)
                    .foregroundStyle(AppColors.success)
                    .padding(.top, AppSpacing.xs)
            }
        }
        .appCard()
        .animation(.snappy, value: isBusy)
    }

    @ViewBuilder
    private var busyContent: some View {
        Text("اليوم مزدحم؟ سوِّ النسخة الصغيرة بس. المهم ما تنقطع السلسلة.")
            .font(.footnote)
            .foregroundStyle(AppColors.secondaryText)

        if pending.isEmpty {
            Label("خلصت الحد الأدنى لليوم، ممتاز", systemImage: "checkmark.seal.fill")
                .font(.subheadline)
                .foregroundStyle(AppColors.success)
        } else {
            ForEach(pending) { habit in
                row(habit, text: habit.minimumText)
            }
        }
    }

    @ViewBuilder
    private var normalContent: some View {
        if atRisk.isEmpty {
            Text("لو وقتك ضيق اليوم، فعّل «يوم مزدحم» وراح تشوف النسخة الصغيرة لكل عادة.")
                .font(.footnote)
                .foregroundStyle(AppColors.secondaryText)
        } else {
            Label("لا تفوّتها مرتين", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.warning)

            ForEach(atRisk) { habit in
                row(habit, text: habit.name)
            }
        }
    }

    private func row(_ habit: Habit, text: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: habit.icon)
                .foregroundStyle(habit.color)
                .frame(width: 28)

            Text(text)
                .font(.subheadline)
                .lineLimit(2)

            Spacer(minLength: 0)

            CompletionButton(isDone: habit.isCompleted(), tint: habit.color) {
                withAnimation(.snappy) { _ = ActivityProgressEngine.toggleHabit(habit, source: "todayFocusCard", in: context) }
                try? context.save()
                Task { await HabitReminder.refresh(habit: habit) }
            }
        }
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    container.mainContext.insert(
        Habit(
            name: "قراءة 20 دقيقة",
            icon: "book.fill",
            colorName: "blue",
            identity: "أنا شخص يقرأ كل يوم",
            minimumVersion: "اقرأ صفحة واحدة"
        )
    )
    return TodayFocusCard()
        .padding()
        .modelContainer(container)
}
