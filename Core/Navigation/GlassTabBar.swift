import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// شريط تنقّل سفلي عائم بزجاج أبل الأصلي (Liquid Glass) مع زر إضافة دائري منفصل على اليمين.
struct GlassTabBar: View {
    @Binding var selection: AppSection
    var badges: [AppSection: Int] = [:]
    let onQuickAdd: (QuickAddTarget) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var appLayoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    private let barHeight: CGFloat = 58

    var body: some View {
        dockContainer {
            HStack(spacing: 10) {
                // كبسولة التبويبات الرئيسية (على اليسار)
                HStack(spacing: 2) {
                    ForEach(AppSection.allCases) { section in
                        tab(section)
                    }
                }
                .environment(\.layoutDirection, appLayoutDirection)
                .padding(5)
                .frame(height: barHeight)
                .frame(maxWidth: 360)
                .modifier(AppleGlassCapsuleStyle())

                // زر الإضافة الدائري المنفصل (على اليمين دائماً)
                addButton
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .animation(
            reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82),
            value: selection
        )
    }

    @ViewBuilder
    private func dockContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                content()
            }
        } else {
            content()
        }
    }

    private func tab(_ section: AppSection) -> some View {
        let isSelected = selection == section
        let badge = badges[section] ?? 0

        return Button {
            guard !isSelected else { return }
            #if canImport(UIKit)
            UISelectionFeedbackGenerator().selectionChanged()
            #endif
            selection = section
        } label: {
            ZStack {
                if isSelected {
                    Capsule(style: .continuous)
                        .fill(selectedPillFill)
                        .overlay {
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                                    lineWidth: 0.75
                                )
                        }
                        .matchedGeometryEffect(id: "selection", in: selectionNamespace)
                }

                VStack(spacing: 3) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                            .symbolEffect(.bounce, value: isSelected)

                        if badge > 0 {
                            Circle()
                                .fill(AppColors.accent)
                                .frame(width: 6, height: 6)
                                .offset(x: 5, y: -2)
                        }
                    }

                    Text(section.title)
                        .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(section.title)
        .accessibilityHint(section.subtitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var addButton: some View {
        if selection == .dashboard {
            Menu {
                Button("مهمة جديدة", systemImage: "checklist") { onQuickAdd(.task) }
                Button("عادة جديدة", systemImage: "repeat") { onQuickAdd(.habit) }
                Button("عملية مالية", systemImage: "banknote.fill") { onQuickAdd(.finance) }
                Button("هدف جديد", systemImage: "target") { onQuickAdd(.goal) }
                Button("تسجيل نوم", systemImage: "moon.stars.fill") { onQuickAdd(.sleep) }
            } label: {
                addButtonLabel
            }
            .accessibilityLabel("إضافة عنصر جديد")
        } else {
            Button {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                switch selection {
                case .dashboard, .planner, .tasks, .analytics, .wellbeing:
                    onQuickAdd(.task)
                case .habits:
                    onQuickAdd(.habit)
                case .goals:
                    onQuickAdd(.goal)
                case .sleep:
                    onQuickAdd(.sleep)
                case .finance:
                    onQuickAdd(.finance)
                case .library, .collections:
                    onQuickAdd(.knowledge)
                }
            } label: {
                addButtonLabel
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("مهمة جديدة", systemImage: "checklist") { onQuickAdd(.task) }
                Button("عادة جديدة", systemImage: "repeat") { onQuickAdd(.habit) }
                Button("عملية مالية", systemImage: "banknote.fill") { onQuickAdd(.finance) }
                Button("هدف جديد", systemImage: "target") { onQuickAdd(.goal) }
                Button("تسجيل نوم", systemImage: "moon.stars.fill") { onQuickAdd(.sleep) }
            }
            .accessibilityLabel("إضافة")
        }
    }

    private var addButtonLabel: some View {
        Image(systemName: "plus")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(Color.primary)
            .frame(width: barHeight, height: barHeight)
            .modifier(AppleGlassCircleStyle())
            .contentShape(Circle())
    }

    private var selectedPillFill: Color {
        if AppTheme.current.visualTheme == .frost {
            return colorScheme == .dark
                ? Color.white.opacity(0.18)
                : Color.white.opacity(0.82)
        }
        if AppTheme.current.visualTheme == .aurora {
            return colorScheme == .dark
                ? Color.white.opacity(0.22)
                : Color.white.opacity(0.65)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.16)
            : Color.black.opacity(0.08)
    }
}

private struct AppleGlassCapsuleStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08),
                            lineWidth: 0.75
                        )
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.14),
                    radius: 18,
                    x: 0,
                    y: 8
                )
        }
    }
}

private struct AppleGlassCircleStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(
                            Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08),
                            lineWidth: 0.75
                        )
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.14),
                    radius: 18,
                    x: 0,
                    y: 8
                )
        }
    }
}

#Preview {
    ZStack(alignment: .bottom) {
        AppColors.screenBackground.ignoresSafeArea()
        GlassTabBar(selection: .constant(.dashboard), badges: [.habits: 2, .tasks: 3]) { _ in }
    }
}
