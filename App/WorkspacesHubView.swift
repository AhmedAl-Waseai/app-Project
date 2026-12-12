import SwiftUI

/// التبويب الرابع على iPhone («المساحات»): بوابة منظمة للتوجيه والتقدم والمساحات المتخصصة
/// مع دعم تثبيت المساحات المفضلة والدفع المباشر (Detail Push) دون تكدس Sheets.
struct WorkspacesHubView: View {
    @Environment(AppTheme.self) private var theme
    @Environment(AppShell.self) private var shell

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var pinnedSections: [AppSection] {
        theme.pinnedWorkspaces
    }

    private var directionSections: [AppSection] {
        AppSectionGroup.direction.sections
    }

    private var specializedSections: [AppSection] {
        AppSectionGroup.workspaces.sections
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if !pinnedSections.isEmpty {
                    pinnedSectionBlock
                }

                workspaceGroupBlock(
                    title: AppSectionGroup.direction.title,
                    systemImage: "scope",
                    tint: AppColors.goalPlum,
                    sections: directionSections
                )

                workspaceGroupBlock(
                    title: AppSectionGroup.workspaces.title,
                    systemImage: "square.grid.2x2.fill",
                    tint: theme.colorIdentity.accent,
                    sections: specializedSections
                )
            }
            .appScreenContent(maxWidth: 740)
        }
        .appScreenBackground()
        .appNativeNavigation(IOSTabHost.workspaces.title, displayMode: .large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    shell.showsSettings = true
                } label: {
                    Label(isEnglish ? "Settings" : "الإعدادات", systemImage: "gearshape.fill")
                }
            }
        }
    }

    private var pinnedSectionBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(
                title: isEnglish ? "Pinned Workspaces" : "المساحات المثبتة",
                systemImage: "pin.fill",
                tint: AppColors.luminousAmber
            )

            LazyVGrid(columns: [GridItem(.flexible(), spacing: AppSpacing.sm), GridItem(.flexible(), spacing: AppSpacing.sm)], spacing: AppSpacing.sm) {
                ForEach(pinnedSections) { section in
                    NavigationLink(value: section) {
                        pinnedCard(for: section)
                    }
                    .buttonStyle(CardButtonStyle())
                    .contextMenu {
                        Button {
                            theme.togglePinnedWorkspace(section)
                        } label: {
                            Label(isEnglish ? "Unpin" : "إزالة التثبيت", systemImage: "pin.slash")
                        }
                    }
                }
            }
        }
    }

    private func pinnedCard(for section: AppSection) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack {
                IconTile(systemImage: section.systemImage, tint: section.domainColor, size: 36)
                Spacer()
                Image(systemName: "pin.fill")
                    .font(.caption2)
                    .foregroundStyle(AppColors.luminousAmber)
            }

            Text(section.title)
                .font(AppTypography.rowTitle)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Text(section.subtitle)
                .font(AppTypography.caption)
                .foregroundStyle(AppColors.secondaryText)
                .lineLimit(2)
        }
        .appCard(padding: 14, cornerRadius: AppRadius.hero, glowTint: section.domainColor)
    }

    private func workspaceGroupBlock(
        title: String,
        systemImage: String,
        tint: Color,
        sections: [AppSection]
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SectionHeader(title: title, systemImage: systemImage, tint: tint)

            VStack(spacing: 0) {
                ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                    NavigationLink(value: section) {
                        workspaceRow(for: section)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        let isPinned = theme.isWorkspacePinned(section)
                        Button {
                            theme.togglePinnedWorkspace(section)
                        } label: {
                            Label(
                                isPinned
                                    ? (isEnglish ? "Unpin" : "إزالة التثبيت")
                                    : (isEnglish ? "Pin to Top" : "تثبيت في الأعلى"),
                                systemImage: isPinned ? "pin.slash" : "pin.fill"
                            )
                        }
                    }

                    if index < sections.count - 1 {
                        Divider().padding(.leading, 58)
                    }
                }
            }
            .appGroupedContainer()
        }
    }

    private func workspaceRow(for section: AppSection) -> some View {
        HStack(spacing: AppSpacing.sm + 4) {
            IconTile(systemImage: section.systemImage, tint: section.domainColor, size: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(section.title)
                    .font(AppTypography.rowTitle)
                    .foregroundStyle(.primary)
                Text(section.subtitle)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if theme.isWorkspacePinned(section) {
                Image(systemName: "pin.fill")
                    .font(.caption2)
                    .foregroundStyle(AppColors.luminousAmber)
            }

            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 12)
        .frame(minHeight: DesignTokens.HitTarget.minimum)
        .contentShape(Rectangle())
    }
}
