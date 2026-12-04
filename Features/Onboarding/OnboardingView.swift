import SwiftUI

/// جولة تعريفية من ثلاث خطوات تظهر مرة واحدة عند أول تشغيل.
struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0

    private struct Page: Identifiable {
        let id: Int
        let icon: String
        let title: String
        let subtitle: String
        let colors: [Color]
    }

    private let pages: [Page] = [
        Page(
            id: 0,
            icon: "sparkles",
            title: "مرحباً بك في Personal OS",
            subtitle: "مساحتك الهادئة لبناء العادات وإنجاز المهام، خطوة صغيرة كل يوم.",
            colors: AppGradient.onboardingWelcome
        ),
        Page(
            id: 1,
            icon: "chart.line.uptrend.xyaxis",
            title: "تقرير يفهمك",
            subtitle: "تفصيل هرمي للمجموعات والعادات، اتجاه أسبوعي، خريطة التزام، ورؤى تلهمك للاستمرار.",
            colors: AppGradient.onboardingReport
        ),
        Page(
            id: 2,
            icon: "bell.badge.fill",
            title: "تذكير في وقته",
            subtitle: "تذكيرات ذكية في أيام تكرار عادتك فقط، ونتخطى الأيام التي أنجزتها مسبقاً.",
            colors: AppGradient.onboardingReminder
        )
    ]

    private var current: Page { pages[min(page, pages.count - 1)] }
    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: current.colors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.45), value: page)

            Circle()
                .fill(.white.opacity(0.08))
                .frame(width: 420, height: 420)
                .offset(x: 170, y: -260)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                HStack {
                    Spacer()

                    if !isLast {
                        Button("تخطي") { onFinish() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

                Spacer()

                VStack(spacing: AppSpacing.lg) {
                    ZStack {
                        Circle()
                            .fill(.white.opacity(0.16))
                        Circle()
                            .strokeBorder(.white.opacity(0.28), lineWidth: 1)

                        Image(systemName: current.icon)
                            .font(.system(size: 46, weight: .semibold))
                            .foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .frame(width: 116, height: 116)
                    .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 12)

                    VStack(spacing: AppSpacing.sm) {
                        Text(current.title)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white)

                        Text(current.subtitle)
                            .font(AppTypography.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.86))
                            .frame(maxWidth: 420)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, AppSpacing.xl)
                .id(page)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))

                Spacer()

                HStack(spacing: 8) {
                    ForEach(pages) { item in
                        Capsule()
                            .fill(.white.opacity(item.id == page ? 0.95 : 0.35))
                            .frame(width: item.id == page ? 22 : 7, height: 7)
                            .animation(.snappy, value: page)
                    }
                }
                .padding(.bottom, AppSpacing.lg)
                .accessibilityHidden(true)

                Button {
                    if isLast {
                        onFinish()
                    } else {
                        withAnimation(.snappy) { page += 1 }
                    }
                } label: {
                    Text(isLast ? "ابدأ الآن" : "التالي")
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(current.colors[1])
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(.white, in: Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, AppSpacing.lg)

                Button("ليست المرة الأولى؟ تخطي") { onFinish() }
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, AppSpacing.sm)
                    .opacity(isLast ? 0 : 1)
            }
            .padding(.bottom, AppSpacing.lg)
        }
        .environment(\.layoutDirection, .rightToLeft)
        #if os(macOS)
        .frame(minWidth: 680, minHeight: 520)
        #endif
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
