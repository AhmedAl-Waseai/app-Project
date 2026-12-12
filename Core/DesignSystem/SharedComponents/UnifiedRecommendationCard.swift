import SwiftUI

/// نموذج عرض قابل للاختبار يحدد الحقول المتاحة فقط للتوصية الموحدة دون اختراع بيانات غير موجودة.
nonisolated struct UnifiedRecommendationDisplayFields: Equatable, Sendable {
    let title: String
    let explanation: String?
    let basisTitle: String
    let sourceEngineTitle: String
    let confidenceTitle: String
    let sufficiencyTitle: String
    let evidence: String?
    let timeWindowLabel: String?
    let priorityReason: String?
    let invalidationCondition: String?
    let validUntilText: String?

    init(from rec: UnifiedRecommendation) {
        self.title = rec.title
        let trimmedExp = rec.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        self.explanation = trimmedExp.isEmpty ? nil : trimmedExp
        self.basisTitle = rec.basis.title
        self.sourceEngineTitle = rec.sourceEngine.title

        switch rec.confidence {
        case .high:   self.confidenceTitle = "ثقة عالية"
        case .medium: self.confidenceTitle = "ثقة متوسطة"
        case .low:    self.confidenceTitle = "ثقة منخفضة"
        }

        switch rec.dataSufficiency {
        case .sufficient:   self.sufficiencyTitle = "بيانات كافية"
        case .limited:      self.sufficiencyTitle = "بيانات محدودة"
        case .insufficient: self.sufficiencyTitle = "بيانات غير كافية"
        }

        let trimmedEvidence = rec.evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        self.evidence = trimmedEvidence.isEmpty ? nil : trimmedEvidence

        let trimmedWindow = rec.timeWindowLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.timeWindowLabel = trimmedWindow.isEmpty ? nil : trimmedWindow

        let trimmedPriority = rec.priorityReason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.priorityReason = trimmedPriority.isEmpty ? nil : trimmedPriority

        let trimmedInvalidation = rec.invalidationCondition?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.invalidationCondition = trimmedInvalidation.isEmpty ? nil : trimmedInvalidation

        if let validUntil = rec.validUntil {
            self.validUntilText = validUntil.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(AppLocale.arabic))
        } else {
            self.validUntilText = nil
        }
    }

    var hasExpandableDetails: Bool {
        priorityReason != nil || invalidationCondition != nil || validUntilText != nil
    }
}

/// بطاقة التوصية الموحدة (D4-B) — تعرض التوصية مع سببها ونوع دليلها ومصدرها وإجراءات المستخدم الآمنة.
struct UnifiedRecommendationCard: View {
    let recommendation: UnifiedRecommendation
    var lifecycleState: RecommendationLifecycleState = .pending
    var actionTitle: String? = nil
    var isCompact: Bool = false
    var onAccept: (() -> Void)? = nil
    var onSnooze: ((RecommendationSnoozeOption) -> Void)? = nil
    var onDismiss: (() -> Void)? = nil
    var onInspect: (() -> Void)? = nil
    var onExecute: (() -> Void)? = nil

    @State private var showsDetails = false

    private var fields: UnifiedRecommendationDisplayFields {
        UnifiedRecommendationDisplayFields(from: recommendation)
    }

    private var domainTint: Color {
        switch recommendation.category {
        case .habit:    return DesignTokens.DomainColor.habits.color
        case .recovery: return AppColors.luminousAmber
        case .goal:     return DesignTokens.DomainColor.goals.color
        case .planning: return DesignTokens.DomainColor.planner.color
        case .review:   return DesignTokens.DomainColor.analytics.color
        case .sleep:    return DesignTokens.DomainColor.sleep.color
        case .workload: return AppColors.luminousAmber
        }
    }

    private var domainIcon: String {
        switch recommendation.category {
        case .habit:    return "repeat"
        case .recovery: return "heart.circle.fill"
        case .goal:     return "target"
        case .planning: return "calendar.day.timeline.left"
        case .review:   return "sparkles"
        case .sleep:    return "moon.stars.fill"
        case .workload: return "bolt.fill"
        }
    }

    private var basisTint: Color {
        switch recommendation.basis {
        case .observedFact:      return AppColors.emerald
        case .heuristicEstimate: return AppColors.luminousAmber
        case .possibility:       return AppColors.secondaryText
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            headerRow

            Text(fields.title)
                .font(isCompact ? .subheadline.weight(.bold) : AppTypography.rowTitle)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let explanation = fields.explanation {
                Text(explanation)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let evidence = fields.evidence {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(domainTint)
                        .padding(.top, 2)
                    Text(evidence)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(domainTint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            metadataStrip

            if fields.hasExpandableDetails && showsDetails {
                detailsBox
            }

            actionsRow
        }
        .appCard(
            padding: isCompact ? AppSpacing.sm : AppSpacing.md,
            cornerRadius: isCompact ? AppRadius.card : AppRadius.hero,
            glowTint: domainTint
        )
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            DomainBadge(title: recommendation.category.title, systemImage: domainIcon, tint: domainTint)

            Text(fields.basisTitle)
                .font(.caption2.weight(.bold))
                .foregroundStyle(basisTint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(basisTint.opacity(0.12), in: Capsule())

            if lifecycleState == .accepted {
                Label("مقبولة", systemImage: "checkmark.circle.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.emerald)
            } else if lifecycleState == .executed {
                Label("نُفذت", systemImage: "checkmark.seal.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(AppColors.emerald)
            }

            Spacer(minLength: 4)

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppColors.secondaryText)
                        .frame(width: 26, height: 26)
                        .background(AppColors.secondarySurface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("تجاهل التوصية")
                .help("تجاهل التوصية")
            }
        }
    }

    private var metadataStrip: some View {
        HStack(spacing: 6) {
            Text(fields.sourceEngineTitle)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)

            Text("·")
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)

            Text(fields.confidenceTitle)
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)

            Text("·")
                .font(.caption2)
                .foregroundStyle(AppColors.secondaryText)

            Text(fields.sufficiencyTitle)
                .font(.caption2.weight(recommendation.dataSufficiency == .insufficient ? .bold : .regular))
                .foregroundStyle(recommendation.dataSufficiency == .insufficient ? AppColors.luminousAmber : AppColors.secondaryText)

            if let window = fields.timeWindowLabel {
                Text("· \(window)")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }

            Spacer(minLength: 0)

            if fields.hasExpandableDetails {
                Button {
                    withAnimation(.snappy) { showsDetails.toggle() }
                } label: {
                    Label(showsDetails ? "إخفاء" : "لماذا؟", systemImage: showsDetails ? "chevron.up" : "info.circle")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(domainTint)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var detailsBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let priorityReason = fields.priorityReason {
                Label("سبب الأولوية: \(priorityReason)", systemImage: "arrow.up.circle")
                    .font(.caption2)
                    .foregroundStyle(.primary)
            }
            if let invalidation = fields.invalidationCondition {
                Label("إعادة التقييم: \(invalidation)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
            if let validUntil = fields.validUntilText {
                Label("صالحة حتى: \(validUntil)", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(AppColors.secondaryText)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.secondarySurface.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var actionsRow: some View {
        HStack(spacing: 8) {
            if let onAccept, lifecycleState == .pending {
                Button(action: onAccept) {
                    Label("قبول", systemImage: "hand.thumbsup")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AppColors.secondarySurface, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if let onSnooze, lifecycleState != .executed {
                Menu {
                    ForEach(RecommendationSnoozeOption.allCases) { option in
                        Button(option.title) {
                            onSnooze(option)
                        }
                    }
                } label: {
                    Label("تأجيل", systemImage: "clock.badge.questionmark")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AppColors.secondarySurface, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if let onInspect {
                Button(action: onInspect) {
                    Label("التفاصيل", systemImage: "sidebar.trailing")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(AppColors.secondarySurface, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            if let onExecute {
                let isExecuted = lifecycleState == .executed
                Button(action: onExecute) {
                    Label(isExecuted ? "تم التنفيذ" : (actionTitle ?? recommendation.suggestedAction ?? "تنفيذ"),
                          systemImage: isExecuted ? "checkmark.seal.fill" : "arrow.forward.circle.fill")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .foregroundStyle(isExecuted ? AppColors.emerald : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isExecuted ? AppColors.emerald.opacity(0.14) : domainTint, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isExecuted)
            }
        }
    }
}
