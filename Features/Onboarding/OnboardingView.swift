import SwiftUI

/// جولة ترحيبية وتعليمية عملية من 4 خطوات تظهر عند أول تشغيل (ويمكن إعادتها من الإعدادات).
struct OnboardingView: View {
    let onFinish: () -> Void

    @AppStorage(AppSettingsKeys.userDisplayName) private var userDisplayName = ""
    @State private var page = 0
    @FocusState private var nameFocused: Bool

    private struct TipItem: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let detail: String
    }

    private struct Page: Identifiable {
        let id: Int
        let icon: String
        let badge: String
        let title: String
        let subtitle: String
        let tips: [TipItem]
        let showsNameField: Bool
        let colors: [Color]
    }

    private let pages: [Page] = [
        Page(
            id: 0,
            icon: "sparkles",
            badge: "أهلاً بك",
            title: "مرحباً بك في Personal OS",
            subtitle: "نظامك الشخصي الهادئ لتنظيم يومك: مهامك، عاداتك، ماليتك، نومك، وأهدافك في مكان واحد بدون تعقيد.",
            tips: [
                TipItem(icon: "checkmark.circle.fill", title: "واجهة عربية ذكية", detail: "تجمع بين البساطة في اليوم والعمق في التقارير."),
                TipItem(icon: "lock.shield.fill", title: "خصوصية كاملة", detail: "بياناتك محفوظة محلياً على جهازك مع نسخ احتياطي بيدك.")
            ],
            showsNameField: true,
            colors: AppGradient.onboardingWelcome
        ),
        Page(
            id: 1,
            icon: "plus.circle.fill",
            badge: "الخطوة 1 · الإدخال السريع",
            title: "اكتب بطريقتك من زر (+)",
            subtitle: "اضغط زر (+) واكتب جملة طبيعية؛ التطبيق يتعرف تلقائياً على النوع والوقت والمبلغ:",
            tips: [
                TipItem(icon: "checklist", title: "مهمة", detail: "«مراجعة التقرير غداً الساعة 5 مساءً مهم»"),
                TipItem(icon: "repeat", title: "عادة", detail: "«قراءة 20 دقيقة يومياً» أو «ماء 8 أكواب»"),
                TipItem(icon: "banknote.fill", title: "مالية", detail: "«غداء 1500» للمصروف أو «دخل 50000» للإيراد"),
                TipItem(icon: "moon.stars.fill", title: "نوم", detail: "«نمت 11 وصحيت 7» لتسجيل ساعات نومك فوراً")
            ],
            showsNameField: false,
            colors: AppGradient.onboardingReport
        ),
        Page(
            id: 2,
            icon: "rectangle.3.group.fill",
            badge: "الخطوة 2 · التنقل والتركيز",
            title: "تنقّل بسهولة وركّز على يومك",
            subtitle: "الشريط السفلي مقسّم لمجموعتين سريعتين لتصل لكل قسم بلمسة واحدة:",
            tips: [
                TipItem(icon: "square.grid.2x2.fill", title: "الرئيسية والأولويات", detail: "اختر أولويات يومك وتابع تقدمك وحالتك المالية في بطاقة واحدة."),
                TipItem(icon: "arrow.left.arrow.right.circle.fill", title: "تبديل شريط الأقسام", detail: "المس «المالية» للانتقال إلى (المالية، النوم، الأهداف)، والمس «الرئيسية» للعودة."),
                TipItem(icon: "alarm.waves.left.and.right.fill", title: "منبه التحدي في النوم", detail: "منبه ذكي لا يُغلق إلا بحل مسألة بسيطة ويسجّل استيقاظك تلقائياً.")
            ],
            showsNameField: false,
            colors: AppGradient.onboardingReminder
        ),
        Page(
            id: 3,
            icon: "slider.horizontal.3",
            badge: "الخطوة 3 · على مقاسك",
            title: "خصّص التطبيق كما يناسبك",
            subtitle: "من الإعدادات يمكنك ضبط كل تفاصيل تجربتك لتناسب أسلوب يومك:",
            tips: [
                TipItem(icon: "paintbrush.pointed.fill", title: "المظهر وترتيب الشريط", detail: "غيّر الألوان والأيقونة، ورتّب أقسام الشريط وبطاقات الرئيسية."),
                TipItem(icon: "faceid", title: "حماية المالية", detail: "فعّل قفل البصمة وإخفاء الأرقام المالية من الإعدادات."),
                TipItem(icon: "square.and.arrow.up", title: "النسخ الاحتياطي", detail: "صدّر كل بياناتك في ملف واحد واستعده في أي وقت دون حذف.")
            ],
            showsNameField: false,
            colors: AppGradient.onboardingWelcome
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
                    if page > 0 {
                        Button {
                            nameFocused = false
                            withAnimation(.snappy) { page -= 1 }
                        } label: {
                            Label("السابق", systemImage: "chevron.right")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    if !isLast {
                        Button("تخطي") {
                            nameFocused = false
                            onFinish()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, AppSpacing.lg)
                .padding(.top, AppSpacing.md)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: AppSpacing.md) {
                        ZStack {
                            Circle()
                                .fill(.white.opacity(0.16))
                            Circle()
                                .strokeBorder(.white.opacity(0.28), lineWidth: 1)

                            Image(systemName: current.icon)
                                .font(.system(size: 38, weight: .semibold))
                                .foregroundStyle(.white)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .frame(width: 88, height: 88)
                        .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 10)
                        .padding(.top, AppSpacing.sm)

                        Text(current.badge)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.18), in: Capsule())

                        VStack(spacing: 6) {
                            Text(current.title)
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.white)

                            Text(current.subtitle)
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.white.opacity(0.88))
                                .frame(maxWidth: 440)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if current.showsNameField {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("بماذا تحب أن نناديك؟ (اختياري)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                                TextField("مثال: أحمد", text: $userDisplayName)
                                    .focused($nameFocused)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(.white.opacity(0.26), lineWidth: 1)
                                    }
                                    .submitLabel(.done)
                            }
                            .frame(maxWidth: 440)
                            .padding(.top, 4)
                        }

                        VStack(spacing: 10) {
                            ForEach(current.tips) { tip in
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: tip.icon)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 34, height: 34)
                                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(tip.title)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.white)
                                        Text(tip.detail)
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.86))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }

                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                                }
                            }
                        }
                        .frame(maxWidth: 440)
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, AppSpacing.lg)
                    .padding(.bottom, AppSpacing.md)
                    .id(page)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                VStack(spacing: AppSpacing.md) {
                    HStack(spacing: 8) {
                        ForEach(pages) { item in
                            Capsule()
                                .fill(.white.opacity(item.id == page ? 0.95 : 0.35))
                                .frame(width: item.id == page ? 22 : 7, height: 7)
                                .animation(.snappy, value: page)
                        }
                    }
                    .accessibilityHidden(true)

                    Button {
                        nameFocused = false
                        if isLast {
                            onFinish()
                        } else {
                            withAnimation(.snappy) { page += 1 }
                        }
                    } label: {
                        Text(isLast ? "ابدأ رحلتك الآن" : "التالي")
                            .font(AppTypography.rowTitle)
                            .foregroundStyle(current.colors[1])
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(.white, in: Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, AppSpacing.lg)
                }
                .padding(.top, AppSpacing.xs)
            }
            .padding(.bottom, AppSpacing.lg)
        }
        .environment(\.layoutDirection, .rightToLeft)
        #if os(macOS)
        .frame(minWidth: 680, minHeight: 580)
        #endif
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
