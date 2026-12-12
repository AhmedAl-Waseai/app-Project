import SwiftUI

/// شريط تركيز مستمر عائم (Persistent Mini Focus Bar) يظهر أثناء جلسة تركيز نشطة
/// عبر التطبيق دون حبس المستخدم داخل شاشة المؤقت.
struct PersistentFocusBar: View {
    let sessionTitle: String
    let remainingSeconds: Int
    let isPaused: Bool
    var tint: Color = AppColors.electricIndigo
    let onTogglePause: () -> Void
    let onStop: () -> Void
    var onTapExpand: (() -> Void)? = nil

    private var formattedRemaining: String {
        let clamped = max(0, remainingSeconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: isPaused ? "pause.circle.fill" : "timer")
                .font(.system(size: DesignTokens.IconSize.md, weight: .semibold))
                .foregroundStyle(tint)

            VStack(alignment: .leading, spacing: 1) {
                Text(sessionTitle)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(isPaused
                    ? (AppLanguage.current() == .english ? "Paused" : "متوقف مؤقتاً")
                    : (AppLanguage.current() == .english ? "Focus active" : "جلسة تركيز نشطة"))
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            .contentShape(Rectangle())
            .onTapGesture { onTapExpand?() }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(AppLanguage.current() == .english ? "Open focus timer: \(sessionTitle)" : "فتح مؤقت التركيز: \(sessionTitle)")

            Spacer(minLength: 4)

            Text(formattedRemaining)
                .font(AppTypography.metric)
                .foregroundStyle(tint)
                .environment(\.layoutDirection, .leftToRight)

            Button(action: onTogglePause) {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: DesignTokens.IconSize.xs, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36).contentShape(Circle())
                    .background(tint, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPaused
                ? (AppLanguage.current() == .english ? "Resume focus" : "استئناف التركيز")
                : (AppLanguage.current() == .english ? "Pause focus" : "إيقاف مؤقت"))

            Button(action: onStop) {
                Image(systemName: "xmark")
                    .font(.system(size: DesignTokens.IconSize.xs, weight: .bold))
                    .foregroundStyle(AppColors.secondaryText)
                    .frame(width: 36, height: 36).contentShape(Circle())
                    .background(AppColors.secondarySurface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppLanguage.current() == .english ? "End focus session" : "إنهاء جلسة التركيز")
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .appControlSurface(shape: Capsule(), tint: tint, interactive: true)
    }
}
