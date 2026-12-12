import SwiftUI

/// شاشة البداية الهادئة عند عدم وجود بيانات كافية (Empty Start) — مع خطوات الإرشاد الثلاث.
struct DashboardEmptyLaunchpad: View {
    let onAddTask: () -> Void
    let onAddHabit: () -> Void
    let onAddGoal: () -> Void

    @Environment(AppTheme.self) private var theme
    private var isEnglish: Bool { AppLanguage.current() == .english }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Label(
                    isEnglish ? "Build Your Best Self, One Day at a Time" : "ابنِ أفضل نسخة منك، يومًا بيوم",
                    systemImage: "sparkles"
                )
                .font(AppTypography.sectionTitle)
                .foregroundStyle(theme.colorIdentity.accent)

                Text(isEnglish
                     ? "Choose your first building block. Your daily command center will adapt automatically."
                     : "اختر أول خطوة الآن، وستتكيف لوحة يومك تلقائيًا مع عاداتك ومهامك وأهدافك.")
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145), spacing: AppSpacing.sm)],
                spacing: AppSpacing.sm
            ) {
                launchpadTile(
                    step: "1",
                    title: isEnglish ? "First Task" : "أول مهمة",
                    subtitle: isEnglish ? "Something to finish today" : "شيء تنجزه اليوم",
                    icon: "checklist",
                    tint: DesignTokens.DomainColor.tasks.color,
                    action: onAddTask
                )
                launchpadTile(
                    step: "2",
                    title: isEnglish ? "Daily Habit" : "عادة يومية",
                    subtitle: isEnglish ? "Small consistent step" : "خطوة صغيرة مستمرة",
                    icon: "repeat",
                    tint: DesignTokens.DomainColor.habits.color,
                    action: onAddHabit
                )
                launchpadTile(
                    step: "3",
                    title: isEnglish ? "Long-Term Goal" : "هدف بعيد",
                    subtitle: isEnglish ? "Direction & milestones" : "اتجاه ومعالم واضحة",
                    icon: "target",
                    tint: DesignTokens.DomainColor.goals.color,
                    action: onAddGoal
                )
            }

            Divider().opacity(0.6)

            VStack(alignment: .leading, spacing: 8) {
                Text(isEnglish ? "How It Works" : "كيف تعمل اللوحة")
                    .font(.subheadline.weight(.bold))

                howItWorksStep(
                    number: isEnglish ? "1" : "١",
                    title: isEnglish ? "Add & Capture" : "أضف والتقط",
                    subtitle: isEnglish ? "A quick task, daily habit, or long-term goal." : "مهمة سريعة، عادة يومية، أو هدف طويل المدى."
                )
                howItWorksStep(
                    number: isEnglish ? "2" : "٢",
                    title: isEnglish ? "Execute from Top" : "نفّذ من الأعلى",
                    subtitle: isEnglish ? "Your dashboard surfaces what matters most right now." : "اللوحة ترتّب الأهم أولاً وتتيح الإنجاز بلمسة."
                )
                howItWorksStep(
                    number: isEnglish ? "3" : "٣",
                    title: isEnglish ? "Close the Loop" : "أغلق الحلقة",
                    subtitle: isEnglish ? "Track your 7-day rhythm and goal runway in one place." : "تابع الإيقاع الأسبوعي ومسار هدفك من نفس المكان."
                )
            }
        }
        .appCard(padding: AppSpacing.md, cornerRadius: AppRadius.card)
    }

    private func launchpadTile(
        step: String,
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 32, height: 32)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Spacer()
                    Text(step)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(tint)
                        .frame(width: 22, height: 22)
                        .background(tint.opacity(0.12), in: Circle())
                }

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(2)
            }
            .padding(AppSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(tint.opacity(0.18), lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(CardButtonStyle())
    }

    private func howItWorksStep(number: String, title: String, subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(theme.colorIdentity.accent)
                .frame(width: 22, height: 22)
                .background(theme.colorIdentity.accent.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}
