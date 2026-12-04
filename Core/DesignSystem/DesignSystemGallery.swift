import SwiftUI

#if DEBUG
/// Preview-only catalog for the design system. It is intentionally not linked
/// from production navigation; open it from the `#Preview` canvas.
struct DesignSystemGallery: View {
    @State private var sampleText = "قراءة 20 دقيقة"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                Text("نظام التصميم")
                    .font(AppTypography.screenTitle)

                group("الخطوط") {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Text("عنوان الشاشة").font(AppTypography.screenTitle)
                        Text("عنوان قسم").font(AppTypography.sectionTitle)
                        Text("عنوان صف").font(AppTypography.rowTitle)
                        Text("نص أساسي للقراءة").font(AppTypography.body)
                        Text("نص مساعد")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColors.secondaryText)
                        Text("٦٥٪").font(AppTypography.metric)
                        Text("١٢").font(AppTypography.metricLarge)
                    }
                }

                group("الأزرار") {
                    HStack(spacing: AppSpacing.sm) {
                        Button("إجراء أساسي") {}
                            .buttonStyle(PrimaryButtonStyle())
                        Button("إجراء ثانوي") {}
                            .buttonStyle(SecondaryButtonStyle())
                        Button("حذف") {}
                            .buttonStyle(DestructiveButtonStyle())
                    }
                }

                group("الشرائح") {
                    HStack(spacing: AppSpacing.sm) {
                        Chip(title: "كل يوم", isSelected: true, tint: AppPalette.indigo.color)
                        Chip(title: "أيام العمل")
                        Chip(
                            title: "قراءة",
                            systemImage: "book.fill",
                            isSelected: true,
                            tint: AppPalette.blue.color
                        )
                    }
                }

                group("البطاقات") {
                    VStack(spacing: AppSpacing.md) {
                        SummaryCard(
                            title: "العادات",
                            systemImage: "checkmark.circle.fill",
                            tint: AppPalette.orange.color,
                            done: 3,
                            total: 5,
                            caption: "باقي عادتان",
                            action: {}
                        )

                        HeroCard {
                            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                                Text("صباح الخير")
                                    .font(AppTypography.screenTitle)
                                Text("إنجاز اليوم 4 من 7")
                                    .font(AppTypography.body)
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                group("حقول النموذج") {
                    FormField(title: "اسم العادة", hint: "اكتب اسماً قصيراً وواضحاً.") {
                        TextField("مثال: قراءة 20 دقيقة", text: $sampleText)
                            .textFieldStyle(.plain)
                    }
                }

                group("مؤشرات التقدم") {
                    HStack(spacing: AppSpacing.lg) {
                        ProgressRing(progress: 0.65, tint: AppPalette.indigo.color)
                            .frame(width: 92, height: 92)

                        VStack(spacing: AppSpacing.md) {
                            ProgressBar(fraction: 0.65, tint: AppPalette.indigo.color)
                            ProgressBar(fraction: 0.3, tint: AppPalette.orange.color)
                        }
                    }
                }

                group("الحالة الفارغة") {
                    EmptyStateView(
                        title: "لا توجد عادات بعد",
                        systemImage: "checkmark.circle",
                        description: "العادات الصغيرة المتكررة تصنع فرقاً كبيراً. ابدأ بواحدة.",
                        actionTitle: "إضافة عادة",
                        action: {}
                    )
                    .frame(minHeight: 260)
                }

                group("التدرجات") {
                    HStack(spacing: AppSpacing.sm) {
                        gradientSwatch(AppGradient.hero, label: "Hero")
                        gradientSwatch(AppGradient.linear(AppGradient.onboardingReport), label: "Report")
                        gradientSwatch(AppGradient.linear(AppGradient.onboardingReminder), label: "Reminder")
                    }
                }
            }
            .appScreenContent()
        }
        .appScreenBackground()
    }

    private func group<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.sectionTitle)
            content()
        }
        .appCard()
    }

    private func gradientSwatch(_ gradient: LinearGradient, label: String) -> some View {
        RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            .fill(gradient)
            .frame(height: 64)
            .overlay {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
    }
}

#Preview("Design System — Light RTL") {
    let theme = AppTheme.preview(accent: AppPalette.indigo.rawValue, appearance: .light)
    return DesignSystemGallery()
        .environment(theme)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.colorScheme, .light)
}

#Preview("Design System — Dark RTL") {
    let theme = AppTheme.preview(accent: AppPalette.indigo.rawValue, appearance: .dark)
    return DesignSystemGallery()
        .environment(theme)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
}

#Preview("Design System — Large Text") {
    let theme = AppTheme.preview(accent: AppPalette.teal.rawValue, appearance: .light, textSize: .xlarge)
    return DesignSystemGallery()
        .environment(theme)
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.xxLarge)
}

#Preview("Design System — Accessibility Text") {
    let theme = AppTheme.preview(accent: AppPalette.indigo.rawValue, appearance: .light)
    return DesignSystemGallery()
        .environment(theme)
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.accessibility3)
}
#endif
