import SwiftUI
import SwiftData
public import Combine

/// مؤقت تركيز تفاعلي للعادات الزمنية (`.duration`) يحدّث التقدّم تلقائياً عند الإكمال.
struct FocusTimerView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let habit: Habit
    let targetMinutes: Int

    @State private var remainingSeconds: Int
    @State private var totalSeconds: Int
    @State private var isRunning = false
    @State private var didComplete = false

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(habit: Habit, targetMinutes: Int) {
        self.habit = habit
        let safeMinutes = max(targetMinutes, 1)
        self.targetMinutes = safeMinutes
        let seconds = safeMinutes * 60
        _remainingSeconds = State(initialValue: seconds)
        _totalSeconds = State(initialValue: seconds)
    }

    private var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        let elapsed = totalSeconds - remainingSeconds
        return min(max(Double(elapsed) / Double(totalSeconds), 0), 1)
    }

    private var formattedTime: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: AppSpacing.xl) {
                Spacer()

                VStack(spacing: 6) {
                    Image(systemName: habit.icon)
                        .font(.title2)
                        .foregroundStyle(habit.color)
                        .frame(width: 48, height: 48)
                        .background(habit.color.opacity(0.14), in: Circle())

                    Text(habit.name)
                        .font(AppTypography.sectionTitle)

                    Text("الهدف: \(targetMinutes) دقيقة")
                        .font(.subheadline)
                        .foregroundStyle(AppColors.secondaryText)
                }

                CountdownRing(
                    progress: progress,
                    tint: didComplete ? AppColors.emerald : habit.color,
                    lineWidth: 14,
                    centerValue: formattedTime,
                    centerSubtitle: didComplete ? "مكتمل" : (isRunning ? "جارٍ التركيز" : "متوقف")
                )
                .frame(width: 210, height: 210)

                HStack(spacing: AppSpacing.md) {
                    Button {
                        withAnimation(.snappy) {
                            isRunning = false
                            remainingSeconds = totalSeconds
                            didComplete = false
                        }
                    } label: {
                        Label("إعادة", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle())

                    Button {
                        withAnimation(.snappy) {
                            isRunning.toggle()
                        }
                    } label: {
                        Label(isRunning ? "إيقاف مؤقت" : "ابدأ", systemImage: isRunning ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        remainingSeconds += 5 * 60
                        totalSeconds += 5 * 60
                    } label: {
                        Text("+5 د")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Button {
                    saveProgressAndClose(completedMinutes: targetMinutes)
                } label: {
                    Label("إكمال وحفظ \(targetMinutes) دقيقة", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: 280)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppColors.emerald)

                Spacer()
            }
            .padding(AppSpacing.lg)
            .appScreenBackground()
            .navigationTitle("مؤقت التركيز")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") {
                        let elapsedMinutes = max((totalSeconds - remainingSeconds) / 60, 0)
                        if elapsedMinutes > 0 && !didComplete {
                            let today = DayKey.today(calendar: .gregorian())
                            let current = HabitProgressService.count(for: habit.id, on: today, in: context)
                            HabitProgressService.setCount(current + elapsedMinutes, for: habit, on: today, in: context)
                            try? context.save()
                        }
                        dismiss()
                    }
                }
            }
            .onReceive(timer) { _ in
                guard isRunning else { return }
                if remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        isRunning = false
                        didComplete = true
                        saveProgressAndClose(completedMinutes: targetMinutes)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    private func saveProgressAndClose(completedMinutes: Int) {
        let today = DayKey.today(calendar: .gregorian())
        HabitProgressService.setCount(completedMinutes, for: habit, on: today, in: context)
        try? context.save()
        WidgetSync.refresh(in: context)
        Task { await HabitReminder.refresh(habit: habit) }
        dismiss()
    }
}
